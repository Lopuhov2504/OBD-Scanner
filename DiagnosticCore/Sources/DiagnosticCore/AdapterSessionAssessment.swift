import Foundation

/// A session-scoped, read-only record of the adapter's reported family and
/// observed standard exchange. No family name establishes advanced support.
public struct AdapterSessionAssessment: Equatable {
    public let sessionID: UUID
    public let family: ReportedAdapterFamily
    public let protocolValue: ELMProtocol
    public let responseLines: Int

    public init(probe: StandardAdapterProbe, session: StandardOBDSessionEvidence) throws {
        guard session.isCurrent(probe.sessionID, observation: probe.identity.protocolObservation),
              probe.responderCount > 0 else { throw ELMConfigurationExecutionError.sessionChanged }
        sessionID = session.sessionID
        family = probe.identity.family
        protocolValue = probe.identity.protocolObservation.selectedProtocol
        responseLines = probe.responderCount
    }

    public func isCurrent(session: StandardOBDSessionEvidence) -> Bool {
        session.sessionID == sessionID && session.observation.selectedProtocol == protocolValue
    }

    public var advancedCapabilities: AdapterCapabilities? { nil }
}

/// Offline classic CAN flow-control window accounting. Not a frame sender.
/// Timestamps are monotonic microseconds from an injected capture clock.
public struct ISO15765FlowWindow {
    public enum Failure: Error, Equatable {
        case noPermission, overflow, waitLimit, blockExhausted, separationViolation, invalidTimestamp
    }
    private var permission = false
    private var blockSize: Int = 0
    private var sent = 0
    private var waits = 0
    private var minimumSpacing: UInt64 = 0
    private var lastTimestamp: UInt64?
    private var lastConsecutive: UInt64?
    private var terminal = false
    public init() {}

    public var requiresControl: Bool {
        !terminal && (!permission || (blockSize != 0 && sent >= blockSize))
    }

    public mutating func observeControl(_ control: ISO15765FlowControlObservation, at timestamp: UInt64) throws {
        guard !terminal else { throw Failure.noPermission }
        try advance(timestamp)
        permission = false
        switch control.status {
        case .overflow:
            terminal = true
            throw Failure.overflow
        case .wait:
            waits += 1
            if waits > 3 { terminal = true; throw Failure.waitLimit }
        case .continueToSend:
            waits = 0
            blockSize = Int(control.blockSize)
            sent = 0
            minimumSpacing = UInt64(control.separationMicroseconds)
            permission = true
        }
    }

    public mutating func observeConsecutive(at timestamp: UInt64) throws {
        guard !terminal, permission else { throw Failure.noPermission }
        if blockSize != 0 && sent >= blockSize {
            terminal = true
            throw Failure.blockExhausted
        }
        try advance(timestamp)
        if let previous = lastConsecutive, timestamp - previous < minimumSpacing {
            terminal = true
            throw Failure.separationViolation
        }
        lastConsecutive = timestamp
        sent += 1
    }

    private mutating func advance(_ timestamp: UInt64) throws {
        if let lastTimestamp, timestamp < lastTimestamp {
            terminal = true
            throw Failure.invalidTimestamp
        }
        lastTimestamp = timestamp
    }
}
