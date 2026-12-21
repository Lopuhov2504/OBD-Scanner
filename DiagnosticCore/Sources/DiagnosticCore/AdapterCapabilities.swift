import Foundation

/// Adapter capabilities must be established by a transport handshake, not by the adapter name.
/// This policy does not send any vehicle commands.
public struct AdapterCapabilities: Equatable {
    public let supportsCAN: Bool
    public let supportsExtendedCAN: Bool
    public let supportsISO15765FlowControl: Bool
    public let receivesCANIdentifiers: Bool
    public let canSelectRequestHeader: Bool

    public init(supportsCAN: Bool, supportsExtendedCAN: Bool = false,
                supportsISO15765FlowControl: Bool, receivesCANIdentifiers: Bool,
                canSelectRequestHeader: Bool) {
        self.supportsCAN = supportsCAN
        self.supportsExtendedCAN = supportsExtendedCAN
        self.supportsISO15765FlowControl = supportsISO15765FlowControl
        self.receivesCANIdentifiers = receivesCANIdentifiers
        self.canSelectRequestHeader = canSelectRequestHeader
    }
}

public enum AdapterGateError: Error, Equatable {
    case unverifiedAdapter
    case missingCAN
    case missingFlowControl
    case missingCANIdentifiers
    case missingHeaderSelection
    case extendedCANUnsupported
    case missingVerifiedRoute
}

/// A fail-closed gate for the future multi-brand diagnostic transport.
/// Standard OBD-II functions remain separate from this advanced ECU path.
public enum AdvancedDiagnosticGate {
    public static func validate(adapter: AdapterCapabilities?, route: VerifiedECURoute?) throws {
        guard let adapter else { throw AdapterGateError.unverifiedAdapter }
        guard let route else { throw AdapterGateError.missingVerifiedRoute }
        guard adapter.supportsCAN else { throw AdapterGateError.missingCAN }
        guard adapter.supportsISO15765FlowControl else { throw AdapterGateError.missingFlowControl }
        guard adapter.receivesCANIdentifiers else { throw AdapterGateError.missingCANIdentifiers }
        guard adapter.canSelectRequestHeader else { throw AdapterGateError.missingHeaderSelection }
        if route.requestCANID > 0x7FF || route.responseCANID > 0x7FF {
            guard adapter.supportsExtendedCAN else { throw AdapterGateError.extendedCANUnsupported }
        }
    }
}

/// Records evidence for adapter capability verification without assuming ELM327 clone parity.
public struct AdapterVerificationRecord: Equatable {
    public let adapterIdentifier: String
    public let observedAt: Date
    public let evidence: String
    public let capabilities: AdapterCapabilities

    public init(adapterIdentifier: String, observedAt: Date,
                evidence: String, capabilities: AdapterCapabilities) {
        self.adapterIdentifier = adapterIdentifier
        self.observedAt = observedAt
        self.evidence = evidence
        self.capabilities = capabilities
    }

    public var isDocumented: Bool {
        !adapterIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
