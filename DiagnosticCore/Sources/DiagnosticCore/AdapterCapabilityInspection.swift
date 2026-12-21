import Foundation

/// User-initiated standard read-only capability check. A protocol change
/// during the check invalidates the connection; no vendor AT/ST command,
/// network switch, ECU write, or session-control service is sent.
public enum AdapterCapabilityInspection {
    public enum Failure: Error, Equatable { case sessionChanged, protocolChanged, malformedReply }
    public struct Result: Equatable {
        public let probe: StandardAdapterProbe
        public let protocolDescription: String
        public let assessment: AdapterSessionAssessment
        public var additionalNetworksVerified: Bool { false }
        public var supportedPIDCount: Int {
            let bitmap = probe.supportedPIDBitmaps.reduce([UInt8](repeating: 0, count: 4)) { result, row in
                zip(result, row).map { $0.0 | $0.1 }
            }
            return bitmap.reduce(0) { $0 + $1.nonzeroBitCount }
        }
        public var summary: String {
            let transport = DiagnosticTransportFamily(protocol: assessment.protocolValue)
            let transportName: String
            switch transport {
            case .iso15765CAN: transportName = "ISO 15765 CAN"
            case .iso9141: transportName = "ISO 9141 (стандартный обмен)"
            case .kwp2000: transportName = "KWP2000 (стандартный обмен)"
            case .j1850: transportName = "SAE J1850"
            case .unsupported: transportName = "Не подтверждён"
            }
            return [
                "Адаптер: \(probe.identity.identity)",
                "Семейство по ответу: \(assessment.family.rawValue)",
                "Протокол: \(protocolDescription) · \(assessment.protocolValue.rawValue)",
                "Транспорт: \(transportName)",
                "Повторный Mode 01: \(assessment.responseLines) строк; PID 01–20: \(supportedPIDCount)",
                "CAN-адресация: \(assessment.protocolValue.identifierBits.map { String($0) + "-bit" } ?? "не применяется")",
                "Расширенные функции, физические шины и заводская K-Line: не подтверждены",
                "Автоматическое переключение шин: отключено"
            ].joined(separator: "\n")
        }
    }

    public static func run(initial: StandardOBDSessionEvidence,
                           sessionIsCurrent: () -> Bool,
                           invalidate: () -> Void,
                           send: (String) async throws -> String) async throws -> Result {
        func checked(_ command: String) async throws -> String {
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
            let body = try await send(command)
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
            guard body.utf8.count <= 65536 else { throw Failure.malformedReply }
            return body
        }
        func verify(_ observation: ELMProtocolObservation) throws {
            guard initial.isCurrent(initial.sessionID, observation: observation) else {
                if sessionIsCurrent() { invalidate() }
                throw Failure.protocolChanged
            }
        }
        let identity = try await checked("ATI")
        let code = try await checked("ATDPN")
        let observed = try AdapterIdentityObservation(identityReply: identity, protocolReply: code)
        try verify(observed.protocolObservation)
        let description = try await checked("ATDP")
        let lines = description.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let actual = lines.first?.uppercased() == "ATDP" ? Array(lines.dropFirst()) : lines
        guard actual.count == 1, let text = actual.first, text.utf8.count <= 128,
              text.utf8.allSatisfy({ (32...126).contains($0) }),
              !["?", "OK", "ERROR", "NO DATA", "STOPPED"].contains(text.uppercased())
        else { throw Failure.malformedReply }
        let reply = try await checked("0100")
        try verify(ELMProtocolObservation(reply: try await checked("ATDPN")))
        let probe = try StandardAdapterProbe(identity: observed, initial: initial,
            sessionID: initial.sessionID, supportedPIDReply: reply)
        return Result(probe: probe, protocolDescription: text,
                      assessment: try AdapterSessionAssessment(probe: probe, session: initial))
    }
}
