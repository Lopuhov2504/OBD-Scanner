import Foundation

/// Evidence of a fresh standard Mode 01 exchange, not advanced adapter validation.
public struct StandardAdapterProbe: Equatable {
    public let sessionID: UUID
    public let identity: AdapterIdentityObservation
    public let responderCount: Int

    public init(identity: AdapterIdentityObservation, initial: StandardOBDSessionEvidence,
                sessionID: UUID, supportedPIDReply: String) throws {
        guard initial.isCurrent(sessionID, observation: identity.protocolObservation) else {
            throw ELMConfigurationExecutionError.sessionChanged
        }
        let value = identity.protocolObservation.selectedProtocol
        guard value != .automatic else { throw ELMProtocolObservationError.invalidReply }
        // ELM-managed headerless standard replies only. For CAN, 0100 is a
        // single-frame standard Mode 01 payload after adapter auto-formatting.
        let rows: [[UInt8]]
        if LegacyOBDExchange.supports(value) {
            rows = try LegacyOBDExchange.decode(body: supportedPIDReply, pid: 0, observation: identity.protocolObservation)
        } else {
            // Same Mode 01 payload layout; no legacy initialization is performed.
            let parsingObservation = try ELMProtocolObservation(reply: "3")
            rows = try LegacyOBDExchange.decode(body: supportedPIDReply, pid: 0, observation: parsingObservation)
        }
        self.sessionID = sessionID
        self.identity = identity
        responderCount = rows.count
    }

    public var advancedCapabilities: AdapterCapabilities? { nil }
}
