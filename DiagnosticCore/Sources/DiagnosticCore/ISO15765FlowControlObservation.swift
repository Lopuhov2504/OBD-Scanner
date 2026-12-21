import Foundation

/// Offline validation of classic-CAN, normal-addressing flow-control frames.
/// These values are for capture analysis only; no bus traffic is emitted.
public struct ISO15765FlowControlObservation: Equatable {
    public enum Status: UInt8 { case continueToSend = 0, wait = 1, overflow = 2 }
    public let status: Status
    public let blockSize: UInt8
    public let separationMicroseconds: Int

    public init(frame: [UInt8]) throws {
        guard (3...8).contains(frame.count), frame[0] >> 4 == 3,
              let status = Status(rawValue: frame[0] & 0x0F) else {
            throw ISOTPError.unsupportedFrameType
        }
        let st = frame[2]
        let micros: Int
        switch st {
        case 0x00...0x7F: micros = Int(st) * 1000
        case 0xF1...0xF9: micros = Int(st - 0xF0) * 100
        default: throw ISOTPError.invalidLength
        }
        self.status = status
        blockSize = frame[1]
        separationMicroseconds = micros
    }
}
