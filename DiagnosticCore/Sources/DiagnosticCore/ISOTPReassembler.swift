import Foundation

/// A transport-agnostic ISO 15765-2 reassembler for already-filtered CAN data bytes.
/// One instance must be used per response CAN identifier; do not mix ECUs.
/// Flow-control frames are emitted by the caller/transport, never by this parser.
public struct ISOTPReassembler {
    private var expectedLength: Int?
    private var buffer: [UInt8] = []
    private var nextSequence: UInt8 = 1

    public init() {}

    public mutating func reset() {
        expectedLength = nil
        buffer.removeAll()
        nextSequence = 1
    }

    /// Returns a complete diagnostic payload, or nil while more frames are needed.
    /// Supports classic CAN (up to 8 bytes/frame) with 12-bit first-frame lengths.
    public mutating func consume(_ frame: [UInt8]) throws -> [UInt8]? {
        do {
            return try consumeValidated(frame)
        } catch {
            reset()
            throw error
        }
    }

    private mutating func consumeValidated(_ frame: [UInt8]) throws -> [UInt8]? {
        guard let header = frame.first else { throw ISOTPError.emptyFrame }
        guard frame.count <= 8 else { throw ISOTPError.invalidLength }
        if expectedLength != nil && header >> 4 != 2 {
            throw ISOTPError.interruptedMessage
        }
        switch header >> 4 {
        case 0:
            let count = Int(header & 0x0F)
            guard count > 0, count <= 7, frame.count >= count + 1 else {
                throw ISOTPError.invalidLength
            }
            reset()
            return Array(frame[1..<(count + 1)])
        case 1:
            guard frame.count >= 3 else { throw ISOTPError.invalidLength }
            let length = Int(header & 0x0F) << 8 | Int(frame[1])
            guard length > 7, length <= 4095 else { throw ISOTPError.invalidLength }
            reset()
            expectedLength = length
            buffer = Array(frame.dropFirst(2).prefix(length))
            return finishIfComplete()
        case 2:
            guard let length = expectedLength else { throw ISOTPError.unexpectedConsecutiveFrame }
            let sequence = header & 0x0F
            guard sequence == nextSequence else {
                reset()
                throw ISOTPError.sequenceMismatch
            }
            guard frame.count >= 2 else { throw ISOTPError.invalidLength }
            nextSequence = (nextSequence &+ 1) & 0x0F
            buffer.append(contentsOf: frame.dropFirst().prefix(length - buffer.count))
            return finishIfComplete()
        default:
            throw ISOTPError.unsupportedFrameType
        }
    }

    private mutating func finishIfComplete() -> [UInt8]? {
        guard let length = expectedLength, buffer.count >= length else { return nil }
        let result = Array(buffer.prefix(length))
        reset()
        return result
    }
}

public enum ISOTPError: Error, Equatable {
    case emptyFrame
    case invalidLength
    case unexpectedConsecutiveFrame
    case sequenceMismatch
    case unsupportedFrameType
    case interruptedMessage
}
