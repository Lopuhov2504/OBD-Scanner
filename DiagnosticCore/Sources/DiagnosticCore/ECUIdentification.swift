import Foundation

/// A scope-specific identification specification. Evidence is provenance metadata,
/// not proof that a document or adapter has been independently validated.
public struct ECUIdentificationSpec: Equatable, Identifiable {
    public enum Field: String, CaseIterable {
        case manufacturer, model, partNumber, softwareVersion, hardwareVersion
    }
    public let id: String
    public let scope: VehicleDiagnosticScope
    public let family: VehicleECUFamily
    public let route: VerifiedECURoute
    public let protocolValue: ELMProtocol
    public let field: Field
    public let did: UInt16
    public let evidence: String
    public let encoding: ECUIdentifierEncoding

    public init(id: String, scope: VehicleDiagnosticScope, family: VehicleECUFamily,
                route: VerifiedECURoute, protocolValue: ELMProtocol, field: Field,
                did: UInt16, evidence: String, encoding: ECUIdentifierEncoding = .ascii) {
        self.id = id
        self.scope = scope
        self.family = family
        self.route = route
        self.protocolValue = protocolValue
        self.field = field
        self.did = did
        self.evidence = evidence
        self.encoding = encoding
    }
}

public enum ECUIdentificationError: Error, Equatable {
    case invalidSpecification
    case duplicateSpecification
    case unregisteredSpecification
    case sessionChanged
    case scopeMismatch
    case protocolMismatch
    case invalidIdentifier
}

public struct ECUIdentificationCatalog {
    public let entries: [ECUIdentificationSpec]
    public init(entries: [ECUIdentificationSpec]) throws {
        var ids = Set<String>()
        var fields = Set<String>()
        for item in entries {
            guard item.scope.isComplete, item.scope.brand == item.route.brand,
                  item.scope.model == item.route.model,
                  !item.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !item.evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let bits = item.protocolValue.identifierBits,
                  item.route.requestCANID <= (bits == 11 ? 0x7FF : 0x1FFFFFFF),
                  item.route.responseCANID <= (bits == 11 ? 0x7FF : 0x1FFFFFFF)
            else { throw ECUIdentificationError.invalidSpecification }
            _ = try VerifiedECURouteCatalog(routes: [item.route])
            let key = [item.scope.brand, item.scope.model, item.scope.generation,
                       String(item.scope.modelYear), item.scope.engine, item.route.id,
                       item.protocolValue.rawValue, item.field.rawValue].joined(separator: "|")
            guard ids.insert(item.id).inserted, fields.insert(key).inserted else {
                throw ECUIdentificationError.duplicateSpecification
            }
        }
        self.entries = entries
    }

    public func specifications(scope: VehicleDiagnosticScope, protocolValue: ELMProtocol) -> [ECUIdentificationSpec] {
        guard scope.isComplete else { return [] }
        return entries.filter { $0.scope == scope && $0.protocolValue == protocolValue }
    }

    // No production factory addresses or DID assignments without independent evidence.
    public static let production = try! ECUIdentificationCatalog(entries: [])
}

public enum ECUIdentifierValue: Equatable {
    case text(String)
    case negative(UInt8)
    case timedOut
}

/// Only a registered, documented ASCII identification field can be read.
/// The injected transport must already have independently verified addressing,
/// adapter capabilities and flow control. This is not a production bus executor.
public enum ECUIdentificationReader {
    public static func read(spec: ECUIdentificationSpec, scope: VehicleDiagnosticScope,
                            observation: ELMProtocolObservation, catalog: ECUIdentificationCatalog,
                            adapter: AdapterCapabilities?, sessionIsCurrent: () -> Bool,
                            now: () -> TimeInterval,
                            send: (String) async throws -> ELMTransportReply) async throws -> ECUIdentifierValue {
        guard catalog.entries.contains(spec) else { throw ECUIdentificationError.unregisteredSpecification }
        guard scope == spec.scope else { throw ECUIdentificationError.scopeMismatch }
        guard observation.selectedProtocol == spec.protocolValue else { throw ECUIdentificationError.protocolMismatch }
        guard sessionIsCurrent() else { throw ECUIdentificationError.sessionChanged }
        let didBytes = [UInt8(spec.did >> 8), UInt8(spec.did & 0xFF)]
        let request = DiagnosticRequest(responseAddress: spec.route.responseCANID,
            service: 0x22, payload: didBytes)
        let result = try await ReadOnlyELMExchange.execute(request: request, route: spec.route,
            catalog: VerifiedECURouteCatalog(routes: [spec.route]), adapter: adapter, now: now) { command in
                guard sessionIsCurrent() else { throw ECUIdentificationError.sessionChanged }
                let reply = try await send(command)
                guard sessionIsCurrent() else { throw ECUIdentificationError.sessionChanged }
                return reply
            }
        guard sessionIsCurrent() else { throw ECUIdentificationError.sessionChanged }
        switch result {
        case .positive(let bytes):
            return .text(try spec.encoding.decode(Array(bytes.dropFirst(2))))
        case .negative(let code): return .negative(code)
        case .timedOut: return .timedOut
        }
    }
}

/// Correlation is a candidate reference only, never ECU identification or authorization.
public struct ECUDiscoveryCorrelation: Equatable {
    public let responder: StandardOBDResponder
    public let referenceIDs: [String]
}

public enum ECUDiscoveryReporting {
    public static func correlate(report: StandardECUDiscoveryReport, scope: VehicleDiagnosticScope?,
                                 catalog: ECUIdentificationCatalog) -> [ECUDiscoveryCorrelation] {
        let specs: [ECUIdentificationSpec]
        if let scope, let protocolValue = ELMProtocol(rawValue: report.protocolCode) {
            specs = catalog.specifications(scope: scope, protocolValue: protocolValue)
        } else { specs = [] }
        return report.responders.map { responder in
            .init(responder: responder, referenceIDs: specs.filter {
                $0.route.responseCANID == responder.identifier &&
                $0.protocolValue.identifierBits == responder.identifierBits
            }.map(\.id).sorted())
        }
    }

    /// Local, shareable text with no VIN, adapter serial, or inferred ECU identities.
    public static func text(report: StandardECUDiscoveryReport, scope: VehicleDiagnosticScope?,
                            catalog: ECUIdentificationCatalog) -> String {
        var lines = ["OBD Scanner Professional — стандартный опрос ECU",
                     "Протокол ELM: \(report.protocolCode)"]
        if let scope {
            lines.append("Выбранный вручную профиль (не идентификация ECU): \(scope.brand) \(scope.model), \(scope.modelYear)")
        }
        if let count = report.headerlessReplyCount {
            lines.append("Строк ответа без адресов: \(count); количество отдельных ECU неизвестно.")
        } else {
            lines.append("Ответившие адреса: \(report.responders.count)")
            for row in correlate(report: report, scope: scope, catalog: catalog) {
                let pids = row.responder.supportedPIDs.map { String(format: "%02X", Int($0)) }.joined(separator: " ")
                lines.append("CAN \(row.responder.address) | PID 01–20: \(pids) | справочных кандидатов: \(row.referenceIDs.count)")
            }
        }
        lines.append("Объём опроса: стандартный Mode 01 PID 00, только чтение.")
        lines.append("Заводских маршрутов в рабочем каталоге: \(ECURouteEvidenceIndex.production.records.count)")
        lines.append("Заводских сетей в рабочем каталоге: \(ECUNetworkInventory.production.entries.count)")
        lines.append("Назначение, номер и версии ECU не подтверждены этим опросом.")
        lines.append("Отсутствие ответа не означает отсутствие блока. Заводской опрос требует проверенных маршрутов.")
        return lines.joined(separator: "\n")
    }
}
