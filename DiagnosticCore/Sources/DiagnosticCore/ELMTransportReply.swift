import Foundation

/// A prompt-terminated reply from a serialized BLE or TCP ELM command stream.
/// No adapter settings or ECU commands are issued by this type.
public struct ELMTransportReply: Equatable {
    public let body: String
    public let trailingData: String

    public init?(buffer: String) {
        guard let prompt = buffer.firstIndex(of: ">") else { return nil }
        body = String(buffer[..<prompt])
        trailingData = String(buffer[buffer.index(after: prompt)...])
    }

    public var hasUnexpectedTrailingData: Bool {
        !trailingData.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var completeTranscript: String { body + ">" + trailingData }
}
