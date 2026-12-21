import Foundation

/// Evidence of a fresh standard Mode 01 exchange, not advanced adapter validation.
public struct StandardAdapterProbe: Equatable {
    public let sessionID: UUID
    public let identity: AdapterIdentityObservation
    public let responderCount: Int
    public let supportedPIDBitmaps: [[UInt8]]

    public init(identity: AdapterIdentityObservation, initial: StandardOBDSessionEvidence,
                sessionID: UUID, supportedPIDReply: String) throws {
        guard initial.isCurrent(sessionID, observation: identity.protocolObservation) else {
            throw ELMConfigurationExecutionError.sessionChanged
        }
        let value = identity.protocolObservation.selectedProtocol
        guard value.isStandardOBDCAN || LegacyOBDExchange.supports(value) ||
              value == .j1850PWM || value == .j1850VPW else {
            throw LegacyOBDExchangeError.unsupportedProtocol
        }
        let rows = try LegacyOBDExchange.decodeStandardHeaderless(body: supportedPIDReply, pid: 0)
        self.sessionID = sessionID
        self.identity = identity
        responderCount = rows.count
        supportedPIDBitmaps = rows
    }

    public var advancedCapabilities: AdapterCapabilities? { nil }
}
