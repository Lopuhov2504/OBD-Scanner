import Foundation

/// Bridges one already completed ELM327 command transcript to the read-only
/// diagnostic pipeline. It does NOT send ELM commands, configure CAN filters,
/// or claim a vehicle ECU has been discovered without a verified route.
public struct ReadOnlyELMResponseBridge {
    private var discovery = ECUDiscoverySession()
    private var expectedResponseAddress: UInt32?
    private var activeRoute: VerifiedECURoute?

    public init() {}

    /// The caller must pass a route backed by independent evidence.
    /// The transport must already have been validated by AdvancedDiagnosticGate.
    public mutating func begin(request: DiagnosticRequest, route: VerifiedECURoute,
                               adapter: AdapterCapabilities?, now: TimeInterval) throws {
        guard expectedResponseAddress == nil else { throw BridgeError.requestAlreadyActive }
        try AdvancedDiagnosticGate.validate(adapter: adapter, route: route)
        guard request.responseAddress == route.responseCANID else {
            throw BridgeError.responseAddressMismatch
        }
        try discovery.beginRead(request, now: now)
        expectedResponseAddress = route.responseCANID
        activeRoute = route
    }

    /// The ELM transport must return a complete, prompt-terminated response.
    /// No partial transcripts are accepted. CAN headers must be present.
    public mutating func receiveCompletedTranscript(_ transcript: String,
                                                     now: TimeInterval) throws -> RequestResult? {
        guard let address = expectedResponseAddress else { throw BridgeError.noActiveRequest }
        let frames = try ELM327CANTextParser.parseTranscript(transcript)
        // Reject unrelated traffic rather than silently accepting a different ECU.
        guard frames.allSatisfy({ $0.identifier == address }) else {
            throw BridgeError.unexpectedCANIdentifier
        }
        var result: RequestResult?
        for (index, frame) in frames.enumerated() {
            if let response = try discovery.consume(address: address, canData: frame.data, now: now) {
                guard index == frames.count - 1 else {
                    cancel()
                    throw BridgeError.unexpectedFramesAfterCompletion
                }
                result = response
            }
        }
        if result != nil {
            expectedResponseAddress = nil
            activeRoute = nil
        }
        return result
    }

    /// Normalizes a complete ELM command reply (including optional echo and final
    /// prompt) before passing strictly validated CAN frames into the pipeline.
    public mutating func receiveELMCommandReply(_ raw: String, expectedCommand: String,
                                                now: TimeInterval) throws -> RequestResult? {
        guard expectedResponseAddress != nil else { throw BridgeError.noActiveRequest }
        let normalized = try ELM327TranscriptNormalizer.normalize(raw, expectedCommand: expectedCommand)
        return try receiveCompletedTranscript(normalized, now: now)
    }

    @discardableResult
    public mutating func expire(now: TimeInterval) -> [UInt32] {
        let expired = discovery.expire(now: now)
        if let address = expectedResponseAddress, expired.contains(address) {
            expectedResponseAddress = nil
            activeRoute = nil
        }
        return expired
    }

    public mutating func cancel() {
        discovery.cancel()
        expectedResponseAddress = nil
        activeRoute = nil
    }

    public var state: ECUDiscoveryState { discovery.state }
}

public enum BridgeError: Error, Equatable {
    case requestAlreadyActive
    case responseAddressMismatch
    case noActiveRequest
    case unexpectedCANIdentifier
    case unexpectedFramesAfterCompletion
}
