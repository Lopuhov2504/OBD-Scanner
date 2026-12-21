import Foundation

/// User-selected context captured at scan start, never inferred from an address.
/// Session identity is used only for validation and never included in exports.
public struct ProfessionalScan {
    public enum Failure: Error { case staleSession, changedProtocol, incompleteProfile }
    public let report: StandardECUDiscoveryReport
    public let scope: VehicleDiagnosticScope?
    public let capturedAt: Date
    public let inspectionCompleted: Bool
    public let stability: AdapterStabilityCheck.Report?

    public init(report: StandardECUDiscoveryReport, scope: VehicleDiagnosticScope?,
                capturedAt: Date, started: UUID, current: UUID?, protocolCode: String?,
                inspected: UUID?, stability: AdapterStabilityCheck.Report?) throws {
        guard started == current else { throw Failure.staleSession }
        guard protocolCode == report.protocolCode else { throw Failure.changedProtocol }
        guard scope?.isComplete ?? true else { throw Failure.incompleteProfile }
        var validator = try ECUDiscoveryHistory()
        try validator.append(report: report, scope: scope, capturedAt: capturedAt)
        self.report = report
        self.scope = scope
        self.capturedAt = capturedAt
        inspectionCompleted = inspected == started
        self.stability = stability.flatMap {
            $0.sessionID == started && $0.protocolValue.rawValue == report.protocolCode ? $0 : nil
        }
    }

    public var catalogStatus: String {
        guard let s = scope else { return "На момент опроса профиль не заполнен" }
        let model = ReferenceVehicleIndex.entries.contains { $0.brand == s.brand && $0.model == s.model }
        let generation = ReferenceGenerationIndex.entries.contains {
            $0.brand == s.brand && $0.model == s.model && $0.code == s.generation && $0.years.contains(s.modelYear)
        }
        let engine = ReferencePowertrainIndex.entries.contains {
            $0.brand == s.brand && $0.model == s.model && $0.generation == s.generation &&
            $0.modelYear == s.modelYear && $0.engine == s.engine
        }
        func match(_ found: Bool) -> String { found ? "есть" : "нет" }
        return "Точные совпадения в справочнике · модель: \(match(model)), поколение и год: \(match(generation)), двигатель для этого года: \(match(engine))"
    }

    public var summary: String {
        var lines = ["Опрос OBD-II · " + ISO8601DateFormatter().string(from: capturedAt),
                     inspectionCompleted ? "Проверка адаптера выполнена в этом сеансе" : "Нет проверки адаптера в этом сеансе"]
        if let stability {
            lines.append("Стабильность: \(stability.completed)/\(stability.requested) · " + (stability.passed ? "пройдено" : "не пройдено"))
            if let average = stability.averageMilliseconds {
                lines.append(String(format: "Средняя задержка ответа: %.0f мс", average))
            }
        } else { lines.append("Нет замера стабильности для этого сеанса и протокола") }
        lines.append(catalogStatus)
        lines.append("Опрос стандартный. Заводская совместимость ЭБУ не подтверждена.")
        return lines.joined(separator: "\n")
    }

    public func save(in history: inout ECUDiscoveryHistory) throws {
        try history.append(report: report, scope: scope, capturedAt: capturedAt)
    }
}
