import Foundation

/// Strict parser for ELM327 textual replies with CAN headers enabled (ATH1).
/// Parsing does not send commands. Lines without an unambiguous CAN ID are rejected.
/// Multi-frame assembly and flow-control remain the transport executor's responsibility.
public struct CANTextFrame: Equatable {
    public let identifier: UInt32
    public let data: [UInt8]

    public init(identifier: UInt32, data: [UInt8]) {
        self.identifier = identifier
        self.data = data
    }
}

public enum CANTextParseError: Error, Equatable {
    case missingHeader
    case invalidHeader
    case invalidByte
    case invalidLength
    case adapterError
    case unsupportedFormat
}

/// Accepts 3-digit 11-bit and 8-digit 29-bit headers followed by 1...8 data bytes.
/// Does not accept ELM prompt, command echo, ISO-TP length prefixes, or indexed lines
/// as payload. Higher-level code should strip prompts and handle adapter errors.
public enum ELM327CANTextParser {
    public static func parseLine(_ line: String) throws -> CANTextFrame {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { throw CANTextParseError.unsupportedFormat }
        if ["NO DATA", "ERROR", "STOPPED", "UNABLE TO CONNECT", "CAN ERROR", "?"].contains(trimmed) {
            throw CANTextParseError.adapterError
        }
        let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard parts.count >= 2 else { throw CANTextParseError.missingHeader }
        let header = parts[0]
        guard header.count == 3 || header.count == 8,
              header.allSatisfy({ $0.isHexDigit }),
              let identifier = UInt32(header, radix: 16) else {
            throw CANTextParseError.invalidHeader
        }
        if header.count == 3 && identifier > 0x7FF { throw CANTextParseError.invalidHeader }
        if header.count == 8 && identifier > 0x1FFFFFFF { throw CANTextParseError.invalidHeader }
        let tokens = Array(parts.dropFirst())
        guard (1...8).contains(tokens.count) else { throw CANTextParseError.invalidLength }
        var data: [UInt8] = []
        for token in tokens {
            guard token.count == 2, let value = UInt8(token, radix: 16) else {
                throw CANTextParseError.invalidByte
            }
            data.append(value)
        }
        return CANTextFrame(identifier: identifier, data: data)
    }

    /// Return successfully parsed frames only when all non-empty lines are valid.
    /// Failing the entire transcript prevents accidental partial ECU identification.
    public static func parseTranscript(_ raw: String) throws -> [CANTextFrame] {
        let lines = raw.components(separatedBy: CharacterSet.newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { throw CANTextParseError.unsupportedFormat }
        return try lines.map(parseLine)
    }
}
