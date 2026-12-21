import Foundation

/// Capture timing policy: thresholds come from the selected, documented
/// transport profile. No universal manufacturer timing values are assumed.
/// This type never issues commands or schedules CAN frames.
public struct DiagnosticCaptureTiming {
    public enum Failure: Error, Equatable { case invalidLimits, nonMonotonic, firstResponseTimeout, interFrameTimeout, totalTimeout, alreadyFinished }
    public let firstResponseLimit: UInt64
    public let interFrameLimit: UInt64
    public let totalLimit: UInt64
    private let startedAt: UInt64
    private var lastFrameAt: UInt64?
    private var finished = false

    public init(startedAt: UInt64, firstResponseLimit: UInt64, interFrameLimit: UInt64, totalLimit: UInt64) throws {
        guard firstResponseLimit > 0, interFrameLimit > 0,
              totalLimit >= firstResponseLimit, totalLimit >= interFrameLimit else { throw Failure.invalidLimits }
        self.startedAt = startedAt
        self.firstResponseLimit = firstResponseLimit
        self.interFrameLimit = interFrameLimit
        self.totalLimit = totalLimit
    }

    public mutating func observeFrame(at timestamp: UInt64, final: Bool) throws {
        guard !finished else { throw Failure.alreadyFinished }
        do {
            try validate(at: timestamp)
            lastFrameAt = timestamp
            finished = final
        } catch { finished = true; throw error }
    }

    public func validate(at timestamp: UInt64) throws {
        guard !finished else { throw Failure.alreadyFinished }
        let previous = lastFrameAt ?? startedAt
        guard timestamp >= previous, timestamp >= startedAt else { throw Failure.nonMonotonic }
        guard timestamp - startedAt <= totalLimit else { throw Failure.totalTimeout }
        guard timestamp - previous <= (lastFrameAt == nil ? firstResponseLimit : interFrameLimit) else {
            throw lastFrameAt == nil ? Failure.firstResponseTimeout : Failure.interFrameTimeout
        }
    }
}

/// K-line captured message validation, not initialization or a K-line driver.
/// Only explicitly documented three-byte ISO9141 headers and checksum are accepted.
/// KWP framing is handled separately; no guessed manufacturer addresses.
public enum ISO9141CaptureDecoder {
    public enum Failure: Error, Equatable { case invalidHeader, invalidLength, checksumMismatch }
    public static func payload(frame: [UInt8], expectedHeader: [UInt8], expectedPayloadLength: Int) throws -> [UInt8] {
        guard expectedHeader.count == 3 else { throw Failure.invalidHeader }
        guard (1...64).contains(expectedPayloadLength), frame.count == expectedPayloadLength + 4 else {
            throw Failure.invalidLength
        }
        guard Array(frame.prefix(3)) == expectedHeader else { throw Failure.invalidHeader }
        let checksum = frame.dropLast().reduce(UInt8(0)) { $0 &+ $1 }
        guard frame.last == checksum else { throw Failure.checksumMismatch }
        return Array(frame.dropFirst(3).dropLast())
    }
}

/// Offline KWP2000 addressed frame parser for the documented format-byte
/// layout with physical/functional target and source bytes. No session init.
public enum KWPCaptureDecoder {
    public enum Failure: Error, Equatable { case invalidFormat, invalidAddress, invalidLength, checksumMismatch }
    public static func payload(frame: [UInt8], expectedTarget: UInt8, expectedSource: UInt8) throws -> [UInt8] {
        guard frame.count >= 5, frame.count <= 260 else { throw Failure.invalidLength }
        let format = frame[0]
        guard format & 0xC0 == 0x80 || format & 0xC0 == 0xC0 else { throw Failure.invalidFormat }
        guard frame[1] == expectedTarget, frame[2] == expectedSource else { throw Failure.invalidAddress }
        let shortLength = Int(format & 0x3F)
        let offset = shortLength == 0 ? 4 : 3
        let length = shortLength == 0 ? Int(frame[3]) : shortLength
        guard length > 0, frame.count == offset + length + 1 else { throw Failure.invalidLength }
        let checksum = frame.dropLast().reduce(UInt8(0)) { $0 &+ $1 }
        guard checksum == frame.last else { throw Failure.checksumMismatch }
        return Array(frame[offset..<(offset + length)])
    }
}

/// A route must match vehicle variant, observed protocol, and a documented
/// network descriptor. Restricted or unknown networks are never planned.
/// The result is a pure address formatting plan; not authorization to send.
public enum ScopedDiagnosticAddressing {
    public enum Failure: Error, Equatable { case routeMissing, networkMissing, networkRestricted, sessionMismatch }
    public static func plan(recordID: String, scope: VehicleDiagnosticScope, market: String,
                            transmission: String, networkID: String,
                            session: StandardOBDSessionEvidence, currentSessionID: UUID,
                            routes: ECURouteEvidenceIndex, networks: ECUNetworkInventory) throws -> CANAddressingPlan {
        guard session.sessionID == currentSessionID else { throw Failure.sessionMismatch }
        let matches = networks.references(scope: scope, market: market, transmission: transmission)
        guard let network = matches.first(where: { $0.id == networkID }) else { throw Failure.networkMissing }
        guard network.access == .standardOBD || network.access == .additionalNetwork else { throw Failure.networkRestricted }
        let protocolValue = session.observation.selectedProtocol
        guard let record = routes.references(scope: scope, market: market, transmission: transmission,
            network: networkID, protocolValue: protocolValue).first(where: { $0.id == recordID }) else {
            throw Failure.routeMissing
        }
        return try CANAddressingPlan(observation: session.observation, route: record.route,
            catalog: VerifiedECURouteCatalog(routes: [record.route]))
    }
}
