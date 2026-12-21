import Foundation

/// A bounded standard OBD stability check. Measures end-to-end prompt reply
/// latency, not CAN frame timing or the physical adapter's clock.
public enum AdapterStabilityCheck {
    public enum Failure: Error, Equatable { case invalidCount, sessionChanged, protocolChanged, invalidClock }
    public struct Report: Equatable {
        public let sessionID: UUID
        public let protocolValue: ELMProtocol
        public let requested: Int
        public let replyMilliseconds: [Double]
        public let failure: String?
        public var completed: Int { replyMilliseconds.count }
        public var passed: Bool { completed == requested && failure == nil }
        public var averageMilliseconds: Double? {
            guard !replyMilliseconds.isEmpty else { return nil }
            return replyMilliseconds.reduce(0,+) / Double(completed)
        }
        public var maximumMilliseconds: Double? { replyMilliseconds.max() }
        public var summary: String {
            var rows = ["Стандартный OBD-II · протокол \(protocolValue.rawValue)",
                        "Корректные ответы: \(completed) из \(requested)"]
            if let averageMilliseconds, let maximumMilliseconds {
                rows.append(String(format: "Средняя задержка: %.0f мс; максимум: %.0f мс", averageMilliseconds, maximumMilliseconds))
            }
            if let failure { rows.append("Тест прерван: " + failure) }
            rows.append("Задержка измерена до prompt адаптера; не является временем CAN-кадра.")
            return rows.joined(separator: "\n")
        }
    }

    public static func run(initial: StandardOBDSessionEvidence, count: Int = 10,
                           sessionIsCurrent: () -> Bool, now: () -> TimeInterval,
                           pause: () async throws -> Void, invalidate: () -> Void,
                           progress: (Int, Int) -> Void = { _, _ in },
                           send: (String) async throws -> String) async throws -> Report {
        guard (1...300).contains(count) else { throw Failure.invalidCount }
        var times: [Double] = []
        func checkSession() throws {
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
        }
        func verifyProtocol() async throws {
            try checkSession()
            let reply = try await send("ATDPN")
            try checkSession()
            let observation: ELMProtocolObservation
            do { observation = try ELMProtocolObservation(reply: reply) }
            catch {
                if sessionIsCurrent() { invalidate() }
                throw error
            }
            guard initial.isCurrent(initial.sessionID, observation: observation) else {
                if sessionIsCurrent() { invalidate() }
                throw Failure.protocolChanged
            }
        }
        func report(_ failure: String?) -> Report {
            .init(sessionID: initial.sessionID, protocolValue: initial.observation.selectedProtocol,
                  requested: count, replyMilliseconds: times, failure: failure)
        }
        try checkSession()
        let value = initial.observation.selectedProtocol
        guard value.isStandardOBDCAN || LegacyOBDExchange.supports(value) ||
            value == .j1850PWM || value == .j1850VPW else { throw LegacyOBDExchangeError.unsupportedProtocol }
        progress(0, count)
        try await verifyProtocol()
        for index in 0..<count {
            do {
                try checkSession()
                let start = now()
                let raw = try await send("0100")
                let end = now()
                try checkSession()
                guard start.isFinite, end.isFinite, end >= start,
                      ((end - start) * 1000).isFinite else { throw Failure.invalidClock }
                _ = try LegacyOBDExchange.decodeStandardHeaderless(body: raw, pid: 0)
                times.append((end - start) * 1000)
                progress(times.count, count)
                if index + 1 < count {
                    if (index + 1).isMultiple(of: 30) { try await verifyProtocol() }
                    try await pause()
                }
            } catch is CancellationError { throw CancellationError() }
            catch {
                // A failed probe never causes a retry or more vehicle traffic.
                return report(String(describing: error))
            }
        }
        do { try await verifyProtocol() }
        catch is CancellationError { throw CancellationError() }
        catch { return report(String(describing: error)) }
        return report(nil)
    }
}
