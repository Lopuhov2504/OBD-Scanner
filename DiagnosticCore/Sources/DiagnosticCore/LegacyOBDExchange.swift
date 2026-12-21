import Foundation

public enum LegacyOBDExchangeError: Error, Equatable {
    case unsupportedProtocol
    case unsupportedPID
    case malformedReply
    case mismatchedResponse
}

/// Standard emissions-related Mode 01 only, using ELM-managed ISO9141/KWP
/// initialization and headerless output (ATH0). Not manufacturer-specific K-line.
public enum LegacyOBDExchange {
    public static func supports(_ value: ELMProtocol) -> Bool {
        [.iso9141, .kwpSlow, .kwpFast].contains(value)
    }

    private static let lengths: [UInt8: Int] = [0x00: 4, 0x05: 1, 0x0C: 2, 0x0D: 1]

    public static func command(pid: UInt8, observation: ELMProtocolObservation) throws -> String {
        guard supports(observation.selectedProtocol) else { throw LegacyOBDExchangeError.unsupportedProtocol }
        guard lengths[pid] != nil else { throw LegacyOBDExchangeError.unsupportedPID }
        return String(format: "01%02X", Int(pid))
    }

    public static func decode(body: String, pid: UInt8,
                              observation: ELMProtocolObservation) throws -> [[UInt8]] {
        let expected = try command(pid: pid, observation: observation)
        guard let length = lengths[pid] else { throw LegacyOBDExchangeError.unsupportedPID }
        var lines = body.components(separatedBy: .newlines)
            .map { $0.uppercased().filter { !$0.isWhitespace } }
            .filter { !$0.isEmpty }
        if lines.first == expected { lines.removeFirst() }
        guard !lines.isEmpty else { throw LegacyOBDExchangeError.malformedReply }
        return try lines.map { line in
            guard line.utf8.count == (length + 2) * 2,
                  line.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) })
            else { throw LegacyOBDExchangeError.malformedReply }
            let chars = Array(line)
            let bytes = try stride(from: 0, to: chars.count, by: 2).map { i -> UInt8 in
                guard let byte = UInt8(String(chars[i...i+1]), radix: 16) else {
                    throw LegacyOBDExchangeError.malformedReply
                }
                return byte
            }
            guard bytes[0] == 0x41, bytes[1] == pid else { throw LegacyOBDExchangeError.mismatchedResponse }
            return Array(bytes.dropFirst(2))
        }
    }

    public static func read(pid: UInt8, observation: ELMProtocolObservation,
                            send: (String) async throws -> ELMTransportReply) async throws -> [[UInt8]] {
        let text = try command(pid: pid, observation: observation)
        try Task.checkCancellation()
        let reply = try await send(text)
        try Task.checkCancellation()
        guard !reply.hasUnexpectedTrailingData else { throw LegacyOBDExchangeError.malformedReply }
        return try decode(body: reply.body, pid: pid, observation: observation)
    }
}

/// A successful standard OBD exchange belongs to exactly one connection.
/// It must not be interpreted as advanced CAN/K-line verification.
public struct StandardOBDSessionEvidence: Equatable {
    public let sessionID: UUID
    public let observation: ELMProtocolObservation
    public init(sessionID: UUID, observation: ELMProtocolObservation) {
        self.sessionID = sessionID
        self.observation = observation
    }
    public func isCurrent(_ id: UUID, observation: ELMProtocolObservation) -> Bool {
        sessionID == id && self.observation.selectedProtocol == observation.selectedProtocol
    }
    public var advancedCapabilities: AdapterCapabilities? { nil }
}
