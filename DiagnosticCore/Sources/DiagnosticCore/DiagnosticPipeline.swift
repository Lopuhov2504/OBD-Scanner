import Foundation

/// A read-only pipeline for already separated CAN data frames.
/// Transport must filter frames by ECU response CAN identifier and handle ISO-TP flow control.
/// This component does not transmit commands or alter vehicle state.
public struct DiagnosticPipeline {
    private var streams: [UInt32: ISOTPReassembler] = [:]
    private var requests = ReadOnlyRequestCoordinator()

    public init() {}

    public mutating func begin(_ request: DiagnosticRequest, now: TimeInterval) throws {
        try requests.begin(request, now: now)
        streams[request.responseAddress] = ISOTPReassembler()
    }

    /// Returns nil for incomplete multi-frame messages or response-pending.
    public mutating func receive(address: UInt32, canData: [UInt8], now: TimeInterval) throws -> RequestResult? {
        guard requests.hasPending(address: address) else {
            throw RequestCoordinatorError.noPendingRequest
        }
        var reassembler = streams[address] ?? ISOTPReassembler()
        do {
            guard let payload = try reassembler.consume(canData) else {
                streams[address] = reassembler
                return nil
            }
            streams[address] = reassembler
            let result = try requests.receive(address: address, payload: payload, now: now)
            if result != nil { streams.removeValue(forKey: address) }
            return result
        } catch {
            streams.removeValue(forKey: address)
            throw error
        }
    }

    @discardableResult
    public mutating func expire(now: TimeInterval) -> [UInt32] {
        let addresses = requests.expire(now: now)
        for address in addresses { streams.removeValue(forKey: address) }
        return addresses
    }

    public mutating func cancelAll() {
        requests.cancelAll()
        streams.removeAll()
    }

    public func hasPending(address: UInt32) -> Bool {
        requests.hasPending(address: address)
    }
}
