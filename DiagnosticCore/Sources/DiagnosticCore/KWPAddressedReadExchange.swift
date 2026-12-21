import Foundation

/// A manufacturer-documented, physical KWP2000 identification route. A
/// standard OBD session alone is not sufficient to instantiate a live route.
/// This supports short addressed request headers and checksum-preserving raw
/// transports. The transport must already have initialized the exact ECU.
/// Reference for service IDs: ISO 14230-3, ReadECUIdentification (1A/5A).
public struct KWPIdentificationRoute: Equatable {
    public enum ReplyFormat: Equatable { case echoedIdentifier, recordOnly }
    public let ecuAddress: UInt8
    public let testerAddress: UInt8
    public let protocolValue: ELMProtocol
    public let identifier: UInt8
    public let replyFormat: ReplyFormat
    public let evidence: String

    public init(ecuAddress: UInt8, testerAddress: UInt8, protocolValue: ELMProtocol,
                identifier: UInt8, replyFormat: ReplyFormat, evidence: String) throws {
        guard ecuAddress != testerAddress,
              protocolValue == .kwpSlow || protocolValue == .kwpFast,
              !evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw KWPAddressedReadExchange.Failure.invalidRoute
        }
        self.ecuAddress = ecuAddress
        self.testerAddress = testerAddress
        self.protocolValue = protocolValue
        self.identifier = identifier
        self.replyFormat = replyFormat
        self.evidence = evidence
    }
}

/// Read-only addressed K-line exchange for an independently verified isolated
/// bench transport. No arbitrary service, session control, security access,
/// writes, or guesses about manufacturer identifiers. No production routes.
public enum KWPAddressedReadExchange {
    public enum Failure: Error, Equatable {
        case invalidRoute, unverifiedTransport, sessionChanged, invalidDeadline, malformedResponse, mismatchedIdentifier
    }

    public static func request(route: KWPIdentificationRoute) -> [UInt8] {
        let bytes: [UInt8] = [0x82, route.ecuAddress, route.testerAddress, 0x1A, route.identifier]
        return bytes + [bytes.reduce(UInt8(0)) { $0 &+ $1 }]
    }

    public static func decode(frame: [UInt8], route: KWPIdentificationRoute) throws -> RequestResult {
        // Only a physical response from the exact initialized ECU is accepted.
        guard let format = frame.first, format & 0xC0 == 0x80 else { throw Failure.malformedResponse }
        let payload = try KWPCaptureDecoder.payload(frame: frame, expectedTarget: route.testerAddress,
                                                     expectedSource: route.ecuAddress)
        if payload.first == 0x7F {
            guard payload.count == 3, payload[1] == 0x1A else { throw Failure.malformedResponse }
            return .negative(payload[2])
        }
        guard payload.first == 0x5A else { throw Failure.malformedResponse }
        switch route.replyFormat {
        case .echoedIdentifier:
            guard payload.count >= 3, payload[1] == route.identifier else { throw Failure.mismatchedIdentifier }
            return .positive(Array(payload.dropFirst(2)))
        case .recordOnly:
            guard payload.count >= 2 else { throw Failure.malformedResponse }
            return .positive(Array(payload.dropFirst()))
        }
    }

    public static func execute(route: KWPIdentificationRoute,
                               approvedRoute: KWPIdentificationRoute?,
                               isolatedBench: Bool,
                               initializedProtocol: ELMProtocol,
                               sessionIsCurrent: () -> Bool, now: () -> TimeInterval,
                               timeout: TimeInterval, invalidate: () -> Void,
                               exchangeRawFrame: ([UInt8]) async throws -> [UInt8]) async throws -> RequestResult {
        guard isolatedBench, approvedRoute == route,
              initializedProtocol == route.protocolValue else { throw Failure.unverifiedTransport }
        guard timeout.isFinite, timeout > 0, timeout <= 10 else { throw Failure.invalidDeadline }
        try Task.checkCancellation()
        guard sessionIsCurrent() else { throw Failure.sessionChanged }
        let started = now()
        guard started.isFinite else { throw Failure.invalidDeadline }
        do {
            let frame = try await exchangeRawFrame(request(route: route))
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
            let finished = now()
            guard finished.isFinite, finished >= started else { throw Failure.invalidDeadline }
            if finished - started > timeout {
                invalidate()
                return .timedOut
            }
            let result = try decode(frame: frame, route: route)
            // This subset has no response-pending handler. Do not retain a
            // session with a possible deferred response.
            if case .negative(0x78) = result { invalidate() }
            return result
        } catch {
            if sessionIsCurrent() { invalidate() }
            throw error
        }
    }
}
