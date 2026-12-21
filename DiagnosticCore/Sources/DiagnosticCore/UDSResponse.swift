import Foundation

/// A read-only, transport-independent UDS response decoder.
/// Input must be an already reassembled UDS application payload (not raw CAN/ISO-TP frames).
public enum UDSResponse: Equatable {
    case positive(service: UInt8, data: [UInt8])
    case negative(requestService: UInt8, code: UInt8)
}

public enum UDSDecodeError: Error, Equatable {
    case empty
    case malformedNegative
    case unexpectedService(expected: UInt8, actual: UInt8)
    case unexpectedRequestService(expected: UInt8, actual: UInt8)
    case malformedPositive
}

public enum UDSDecoder {
    /// Validates response correlation with a single outstanding UDS request.
    /// 0x78 (response pending) is returned as a negative response, not treated as success.
    public static func decode(_ payload: [UInt8], requestService: UInt8) throws -> UDSResponse {
        guard let service = payload.first else { throw UDSDecodeError.empty }
        if service == 0x7F {
            guard payload.count == 3 else { throw UDSDecodeError.malformedNegative }
            guard payload[1] == requestService else {
                throw UDSDecodeError.unexpectedRequestService(expected: requestService, actual: payload[1])
            }
            return .negative(requestService: payload[1], code: payload[2])
        }
        let expected = requestService &+ 0x40
        guard service == expected else {
            throw UDSDecodeError.unexpectedService(expected: expected, actual: service)
        }
        return .positive(service: service, data: Array(payload.dropFirst()))
    }

    /// ReadDataByIdentifier (0x22) response must echo the requested 2-byte DID.
    public static func readDID(_ payload: [UInt8], did: UInt16) throws -> [UInt8] {
        let response = try decode(payload, requestService: 0x22)
        guard case let .positive(_, data) = response else { throw UDSDecodeError.malformedPositive }
        guard data.count >= 2 else { throw UDSDecodeError.malformedPositive }
        let returnedDID = UInt16(data[0]) << 8 | UInt16(data[1])
        guard returnedDID == did else { throw UDSDecodeError.malformedPositive }
        return Array(data.dropFirst(2))
    }
}
