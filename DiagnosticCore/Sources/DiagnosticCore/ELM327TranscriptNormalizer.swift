import Foundation

/// Sanitizes a *completed* ELM327 command reply before strict CAN-frame parsing.
/// This is a pure transformation: it never sends commands or changes an ECU.
public enum ELM327TranscriptNormalizer {
    public static func normalize(_ raw: String, expectedCommand: String) throws -> String {
        guard raw.contains(">") else { throw TranscriptNormalizationError.missingPrompt }
        let segments = raw.components(separatedBy: ">")
        guard segments.count == 2,
              segments[1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw TranscriptNormalizationError.unexpectedTrailingData }
        let expected = expectedCommand.uppercased().filter { !$0.isWhitespace }
        guard !expected.isEmpty else { throw TranscriptNormalizationError.invalidCommand }
        var frames: [String] = []
        for rawLine in segments[0].components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let collapsed = line.uppercased().filter { !$0.isWhitespace }
            if collapsed == expected { continue }
            frames.append(line)
        }
        guard !frames.isEmpty else { throw TranscriptNormalizationError.noCANFrames }
        // Every remaining line must be a strict, header-bearing CAN frame.
        _ = try ELM327CANTextParser.parseTranscript(frames.joined(separator: "\n"))
        return frames.joined(separator: "\n")
    }
}

public enum TranscriptNormalizationError: Error, Equatable {
    case missingPrompt
    case unexpectedTrailingData
    case invalidCommand
    case noCANFrames
}
