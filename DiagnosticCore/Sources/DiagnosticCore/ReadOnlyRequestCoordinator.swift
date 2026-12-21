import Foundation

/// A single outstanding read-only diagnostic request, isolated per ECU response address.
/// The caller is responsible for serializing transport writes and scheduling timeouts.
public struct DiagnosticRequest: Equatable {
    public let responseAddress: UInt32
    public let service: UInt8
    public let payload: [UInt8]
    public let timeoutSeconds: TimeInterval

    public init(responseAddress: UInt32, service: UInt8, payload: [UInt8], timeoutSeconds: TimeInterval = 2) {
        self.responseAddress = responseAddress
        self.service = service
        self.payload = payload
        self.timeoutSeconds = timeoutSeconds
    }
}

public enum RequestResult: Equatable {
    case positive([UInt8])
    case negative(UInt8)
    case timedOut
}

public enum RequestCoordinatorError: Error, Equatable {
    case busy(UInt32)
    case invalidTimeout
    case mismatchedResponseAddress
    case noPendingRequest
    case malformedResponse
}

/// No write/routine/security-access commands are allowed in this read-only coordinator.
public struct ReadOnlyRequestCoordinator {
    private struct Pending {
        let request: DiagnosticRequest
        var deadline: TimeInterval
        let hardDeadline: TimeInterval
    }

    private var pending: [UInt32: Pending] = [:]
    private static let readOnlyServices: Set<UInt8> = [0x01, 0x02, 0x03, 0x07, 0x09, 0x0A, 0x19, 0x22]

    public init() {}

    public mutating func begin(_ request: DiagnosticRequest, now: TimeInterval) throws {
        guard Self.readOnlyServices.contains(request.service) else {
            throw RequestCoordinatorError.malformedResponse
        }
        guard request.timeoutSeconds.isFinite, request.timeoutSeconds > 0, now.isFinite else {
            throw RequestCoordinatorError.invalidTimeout
        }
        guard pending[request.responseAddress] == nil else {
            throw RequestCoordinatorError.busy(request.responseAddress)
        }
        pending[request.responseAddress] = Pending(request: request, deadline: now + request.timeoutSeconds, hardDeadline: now + request.timeoutSeconds * 3)
    }

    /// The transport must already have removed CAN/ISO-TP framing.
    /// Returns nil for a correctly correlated UDS 0x78 pending response.
    public mutating func receive(address: UInt32, payload: [UInt8], now: TimeInterval) throws -> RequestResult? {
        guard var current = pending[address] else { throw RequestCoordinatorError.noPendingRequest }
        guard now.isFinite, now <= current.deadline else {
            pending.removeValue(forKey: address)
            return .timedOut
        }
        let decoded: UDSResponse
        do {
            decoded = try UDSDecoder.decode(payload, requestService: current.request.service)
        } catch {
            throw RequestCoordinatorError.malformedResponse
        }
        switch decoded {
        case .positive(_, let data):
            pending.removeValue(forKey: address)
            return .positive(data)
        case .negative(_, let code) where code == 0x78:
            // A response-pending NRC is not success and cannot extend the deadline indefinitely.
            current.deadline = min(current.hardDeadline, now + current.request.timeoutSeconds)
            pending[address] = current
            return nil
        case .negative(_, let code):
            pending.removeValue(forKey: address)
            return .negative(code)
        }
    }

    public mutating func expire(now: TimeInterval) -> [UInt32] {
        let expired = pending.filter { now >= $0.value.deadline }.map(\.key).sorted()
        for address in expired { pending.removeValue(forKey: address) }
        return expired
    }

    public mutating func cancelAll() {
        pending.removeAll()
    }

    public func hasPending(address: UInt32) -> Bool {
        pending[address] != nil
    }
}
