import Foundation

/// Receiver-side flow control for a single already-requested, classic CAN
/// ISO-TP response using normal addressing. The caller must own an isolated,
/// verified raw CAN interface and provide real frame timestamps.
/// Not connected to ELM text/prompt transport: it cannot confirm wire timing.
/// Reference: https://docs.kernel.org/networking/iso15765-2.html
public struct ISOTPReceiveController {
    public enum Failure: Error, Equatable {
        case invalidProfile, invalidState, invalidFrame, wrongAddress, missingFlowControlConfirmation
    }
    public enum Action: Equatable {
        case awaitFrame
        case sendFlowControl(CANTextFrame)
        case complete([UInt8])
    }
    private enum Phase { case initial, awaitingControlConfirmation, receiving, complete, failed }
    private var phase = Phase.initial
    private var capture: ISOTPCaptureValidator
    private let tx: UInt32
    private let rx: UInt32
    private let control: CANTextFrame
    private let blockSize: Int
    private let maximumPayload: Int
    private var blockCount = 0

    public init(addressing: CANAddressingPlan, timing: DiagnosticCaptureTiming,
                blockSize: UInt8, separationCode: UInt8,
                maximumPayload: Int = 4095, padding: UInt8? = nil) throws {
        guard let tx = UInt32(addressing.requestHeader, radix: 16),
              let rx = UInt32(addressing.responseHeader, radix: 16),
              tx != rx, (7...4095).contains(maximumPayload) else { throw Failure.invalidProfile }
        var bytes: [UInt8] = [0x30, blockSize, separationCode]
        _ = try ISO15765FlowControlObservation(frame: bytes)
        if let padding { bytes += Array(repeating: padding, count: 5) }
        self.tx = tx
        self.rx = rx
        self.control = CANTextFrame(identifier: tx, data: bytes)
        self.blockSize = Int(blockSize)
        self.maximumPayload = maximumPayload
        self.capture = ISOTPCaptureValidator(addressing: addressing, timing: timing)
    }

    /// The returned action is an instruction for an external raw CAN transport.
    /// No more consecutive frames are accepted until that transport confirms FC.
    public mutating func receive(_ frame: CANTextFrame, at timestamp: UInt64) throws -> Action {
        do {
            guard phase != .awaitingControlConfirmation else { throw Failure.missingFlowControlConfirmation }
            guard phase == .initial || phase == .receiving else { throw Failure.invalidState }
            guard frame.identifier == rx else { throw Failure.wrongAddress }
            guard let first = frame.data.first else { throw Failure.invalidFrame }
            let pci = first >> 4
            if phase == .initial {
                if pci == 1 {
                    guard frame.data.count == 8 else { throw Failure.invalidFrame }
                    let length = Int(first & 0x0F) << 8 | Int(frame.data[1])
                    guard length <= maximumPayload else { throw Failure.invalidFrame }
                } else if pci != 0 { throw Failure.invalidFrame }
            } else {
                guard pci == 2 else { throw Failure.invalidFrame }
            }
            if let payload = try capture.observe(identifier: frame.identifier, data: frame.data, at: timestamp) {
                try capture.finish()
                phase = .complete
                return .complete(payload)
            }
            if phase == .initial {
                phase = .awaitingControlConfirmation
                return .sendFlowControl(control)
            }
            if blockSize != 0 {
                blockCount += 1
                if blockCount == blockSize {
                    phase = .awaitingControlConfirmation
                    return .sendFlowControl(control)
                }
            }
            return .awaitFrame
        } catch { phase = .failed; throw error }
    }

    /// Confirm only a successful physical transmission of the exact requested FC.
    /// A transport acknowledgement alone is not a wire timestamp.
    public mutating func confirmFlowControl(_ frame: CANTextFrame, at timestamp: UInt64) throws {
        do {
            guard phase == .awaitingControlConfirmation, frame.identifier == tx,
                  frame == control else { throw Failure.invalidState }
            _ = try capture.observe(identifier: frame.identifier, data: frame.data, at: timestamp)
            blockCount = 0
            phase = .receiving
        } catch { phase = .failed; throw error }
    }

    public mutating func finish() throws {
        guard phase == .complete else { phase = .failed; throw Failure.invalidState }
        try capture.finish()
    }

    public mutating func cancel() { phase = .failed }
}
