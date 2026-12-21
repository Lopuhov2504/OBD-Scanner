import Foundation

/// Strict offline validation of a normal-addressing, classic CAN multi-frame
/// response, including captured flow-control frames from the tester.
/// No physical transmission, pin selection or scheduling is implemented.
public struct ISOTPCaptureValidator {
    public enum Failure: Error, Equatable {
        case wrongAddress, invalidFrame, invalidState, incomplete, alreadyComplete, nonMonotonic
    }
    private enum Phase { case initial, receiving, complete, failed }
    private var phase = Phase.initial
    private var assembler = ISOTPReassembler()
    private var window = ISO15765FlowWindow()
    private var timing: DiagnosticCaptureTiming
    private var totalLength = 0
    private var receivedLength = 0
    private var lastTimestamp: UInt64?
    private let addressing: CANAddressingPlan

    public init(addressing: CANAddressingPlan, timing: DiagnosticCaptureTiming) {
        self.addressing = addressing
        self.timing = timing
    }

    /// End of a bounded capture. Missing frames cannot be counted as success.
    public mutating func finish() throws {
        guard phase == .complete else { phase = .failed; throw Failure.incomplete }
    }

    /// Input must use a monotonic capture clock in microseconds. The response
    /// direction is determined by the documented address pair, not by guessing.
    public mutating func observe(identifier: UInt32, data: [UInt8], at timestamp: UInt64) throws -> [UInt8]? {
        do {
            guard phase != .failed else { throw Failure.invalidState }
            guard phase != .complete else { throw Failure.alreadyComplete }
            if let lastTimestamp, timestamp < lastTimestamp { throw Failure.nonMonotonic }
            lastTimestamp = timestamp
            guard let first = data.first, data.count <= 8 else { throw Failure.invalidFrame }
            let response = UInt32(addressing.responseHeader, radix: 16)
            let request = UInt32(addressing.requestHeader, radix: 16)
            if identifier == request, first >> 4 == 3 {
                guard phase == .receiving, window.requiresControl else { throw Failure.invalidState }
                try timing.validate(at: timestamp)
                try window.observeControl(ISO15765FlowControlObservation(frame: data), at: timestamp)
                return nil
            }
            guard identifier == response else { throw Failure.wrongAddress }
            switch first >> 4 {
            case 0:
                guard phase == .initial else { throw Failure.invalidState }
                guard let payload = try assembler.consume(data) else { throw Failure.incomplete }
                try timing.observeFrame(at: timestamp, final: true)
                phase = .complete
                return payload
            case 1:
                guard phase == .initial, data.count == 8 else { throw Failure.invalidFrame }
                totalLength = Int(first & 0x0F) << 8 | Int(data[1])
                guard (8...4095).contains(totalLength) else { throw Failure.invalidFrame }
                receivedLength = 6
                _ = try assembler.consume(data)
                try timing.observeFrame(at: timestamp, final: false)
                phase = .receiving
                return nil
            case 2:
                guard phase == .receiving else { throw Failure.invalidState }
                let remaining = totalLength - receivedLength
                guard remaining > 0, data.count >= min(remaining, 7) + 1,
                      remaining <= 7 || data.count == 8 else { throw Failure.invalidFrame }
                try window.observeConsecutive(at: timestamp)
                let payload = try assembler.consume(data)
                receivedLength += min(data.count - 1, remaining)
                try timing.observeFrame(at: timestamp, final: payload != nil)
                if payload != nil { phase = .complete }
                return payload
            default: throw Failure.invalidFrame
            }
        } catch { phase = .failed; throw error }
    }
}

/// A network name does not prove its bitrate or physical wiring. Only
/// independently documented observations can be matched; no bus switching.
public struct CANNetworkObservation: Equatable {
    public let networkID: String
    public let bitrate: Int
    public let identifierBits: Int
    public let sessionID: UUID

    public init(networkID: String, session: StandardOBDSessionEvidence) throws {
        let value = session.observation.selectedProtocol
        guard !networkID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              value.isStandardOBDCAN, let bits = value.identifierBits else {
            throw CANAddressingPlanError.unsupportedProtocol
        }
        self.networkID = networkID
        identifierBits = bits
        bitrate = value == .can11Bit500 || value == .can29Bit500 ? 500_000 : 250_000
        sessionID = session.sessionID
    }

    public func matches(networkID: String, session: StandardOBDSessionEvidence) -> Bool {
        guard let candidate = try? Self(networkID: networkID, session: session) else { return false }
        return candidate == self
    }
}
