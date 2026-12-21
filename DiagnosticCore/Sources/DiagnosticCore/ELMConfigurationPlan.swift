import Foundation

public enum ELMConfigurationError: Error, Equatable {
    case invalidAcknowledgement
}

/// Local adapter configuration only. No ECU diagnostic payload is sent.
/// Acknowledgements do not prove physical CAN or flow-control capability.
public struct ELMConfigurationPlan: Equatable {
    public let addressing: CANAddressingPlan
    public let commands: [String]

    public init(observation: ELMProtocolObservation, route: VerifiedECURoute,
                catalog: VerifiedECURouteCatalog, adapter: AdapterCapabilities?) throws {
        try AdvancedDiagnosticGate.validate(adapter: adapter, route: route)
        let addressing = try CANAddressingPlan(observation: observation, route: route, catalog: catalog)
        if addressing.identifierBits == 29 && adapter?.supportsExtendedCAN != true {
            throw AdapterGateError.extendedCANUnsupported
        }
        self.addressing = addressing
        // Explicit formatting for the strict header-bearing CAN parser.
        // Hardware verification of these settings is required before live use.
        commands = ["ATE0", "ATL0", "ATS1", "ATH1", "ATCAF0", "ATCFC1",
                    "ATSH" + addressing.requestHeader]
    }

    /// Accept only a single OK, optionally preceded by the exact command echo.
    /// Input is the body of an already prompt-framed transport response.
    public static func validateAcknowledgement(_ body: String, command: String) throws {
        var lines = body.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        let expected = command.uppercased().filter { !$0.isWhitespace }
        if let first = lines.first, first.filter({ !$0.isWhitespace }) == expected {
            lines.removeFirst()
        }
        guard lines == ["OK"] else { throw ELMConfigurationError.invalidAcknowledgement }
    }
}
