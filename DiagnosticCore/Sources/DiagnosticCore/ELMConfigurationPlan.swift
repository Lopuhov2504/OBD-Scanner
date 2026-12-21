import Foundation

public enum ELMConfigurationError: Error, Equatable {
    case invalidAcknowledgement
}

/// Local adapter configuration only. No ECU diagnostic payload is sent.
/// Acknowledgements do not prove physical CAN or flow-control capability.
public struct ELMConfigurationPlan: Equatable {
    public let addressing: CANAddressingPlan
    public let commands: [String]
    public let flowControlSeparationCode: UInt8

    public init(observation: ELMProtocolObservation, route: VerifiedECURoute,
                catalog: VerifiedECURouteCatalog, adapter: AdapterCapabilities?,
                flowControlSeparationCode: UInt8 = 0) throws {
        try AdvancedDiagnosticGate.validate(adapter: adapter, route: route)
        let addressing = try CANAddressingPlan(observation: observation, route: route, catalog: catalog)
        if addressing.identifierBits == 29 && adapter?.supportsExtendedCAN != true {
            throw AdapterGateError.extendedCANUnsupported
        }
        // Use the documented adapter-side receiver FC mode (ELM327L DSB,
        // pp. 18–19, 62). Unlike an iOS timer, the adapter can answer FF on wire.
        // BS=0: no further flow-control window is requested. STmin is explicit
        // and must be selected by the verified transport profile before live use.
        _ = try ISO15765FlowControlObservation(frame: [0x30, 0x00, flowControlSeparationCode])
        self.addressing = addressing
        self.flowControlSeparationCode = flowControlSeparationCode
        let controlData = String(format: "3000%02X", Int(flowControlSeparationCode))
        // Disable FC before changing the route, constrain RX before enabling
        // custom FC, and never rely on automatic arithmetic for factory IDs.
        // Acknowledgements alone are not physical evidence. Production is gated.
        commands = ["ATE0", "ATL0", "ATS1", "ATH1", "ATCFC0", "ATCAF0",
                    "ATSH" + addressing.requestHeader,
                    "ATCRA" + addressing.responseHeader,
                    "ATFCSH" + addressing.requestHeader,
                    "ATFCSD" + controlData, "ATFCSM1", "ATCFC1"]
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
