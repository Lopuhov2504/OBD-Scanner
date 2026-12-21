import Foundation

public enum LegacyOBDExchangeError: Error, Equatable {
    case unsupportedProtocol
    case unsupportedPID
    case malformedReply
    case mismatchedResponse
    case noData
    case ambiguousResponders
}

/// Standard emissions-related Mode 01 only, using ELM-managed ISO9141/KWP
/// initialization and headerless output (ATH0). Not manufacturer-specific K-line.
public enum LegacyOBDExchange {
    public static func supports(_ value: ELMProtocol) -> Bool {
        [.iso9141, .kwpSlow, .kwpFast].contains(value)
    }

    // SAE Mode 01 fixed-width payloads used by the app. No proprietary PIDs.
    private static let lengths: [UInt8: Int] = [
        0x00: 4, 0x01: 4, 0x04: 1, 0x05: 1, 0x06: 1, 0x07: 1,
        0x0B: 1, 0x0C: 2, 0x0D: 1, 0x0F: 1, 0x10: 2, 0x11: 1,
        0x20: 4, 0x2F: 1, 0x40: 4, 0x42: 2, 0x5C: 1, 0x60: 4, 0x80: 4
    ]

    public static func command(pid: UInt8, observation: ELMProtocolObservation) throws -> String {
        guard supports(observation.selectedProtocol) else { throw LegacyOBDExchangeError.unsupportedProtocol }
        guard lengths[pid] != nil else { throw LegacyOBDExchangeError.unsupportedPID }
        return String(format: "01%02X", Int(pid))
    }

    public static func decode(body: String, pid: UInt8,
                              observation: ELMProtocolObservation) throws -> [[UInt8]] {
        _ = try command(pid: pid, observation: observation)
        return try decodeStandardHeaderless(body: body, pid: pid)
    }

    /// The fixed Mode 01 payload is shared by ELM-managed standard protocols.
    /// No K-line protocol is fabricated to parse a CAN response.
    static func decodeStandardHeaderless(body: String, pid: UInt8) throws -> [[UInt8]] {
        guard body.utf8.count <= 65536 else { throw LegacyOBDExchangeError.malformedReply }
        guard let length = lengths[pid] else { throw LegacyOBDExchangeError.unsupportedPID }
        let expected = String(format: "01%02X", Int(pid))
        var lines = body.components(separatedBy: .newlines)
            .map { $0.uppercased().filter { !$0.isWhitespace } }
            .filter { !$0.isEmpty }
        if lines.first == expected { lines.removeFirst() }
        if lines == ["NODATA"] { throw LegacyOBDExchangeError.noData }
        guard !lines.isEmpty, lines.count <= 256 else { throw LegacyOBDExchangeError.malformedReply }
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

    /// Headerless legacy replies cannot identify a responder. Accept a scalar
    /// only when every validated responder returned identical bytes.
    public static func singleValue(body: String, pid: UInt8,
                                   observation: ELMProtocolObservation) throws -> [UInt8] {
        let values = try decode(body: body, pid: pid, observation: observation)
        guard let first = values.first, values.allSatisfy({ $0 == first }) else {
            throw LegacyOBDExchangeError.ambiguousResponders
        }
        return first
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
