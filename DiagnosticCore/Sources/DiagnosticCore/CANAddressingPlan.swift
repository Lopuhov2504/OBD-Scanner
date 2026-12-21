import Foundation

public enum CANAddressingPlanError: Error, Equatable {
    case unsupportedProtocol
    case addressOutOfRange
    case identicalAddresses
    case routeNotRegistered
}

/// A configuration plan only. Constructing it never sends adapter commands.
/// An observed protocol alone does not establish adapter capabilities.
public struct CANAddressingPlan: Equatable {
    public let identifierBits: Int
    public let requestHeader: String
    public let responseHeader: String

    public init(observation: ELMProtocolObservation, route: VerifiedECURoute,
                catalog: VerifiedECURouteCatalog) throws {
        guard catalog.routes.contains(route) else {
            throw CANAddressingPlanError.routeNotRegistered
        }
        guard let bits = observation.selectedProtocol.identifierBits else {
            throw CANAddressingPlanError.unsupportedProtocol
        }
        let maxAddress: UInt32 = bits == 11 ? 0x7FF : 0x1FFFFFFF
        guard route.requestCANID <= maxAddress, route.responseCANID <= maxAddress else {
            throw CANAddressingPlanError.addressOutOfRange
        }
        guard route.requestCANID != route.responseCANID else {
            throw CANAddressingPlanError.identicalAddresses
        }
        identifierBits = bits
        let format = bits == 11 ? "%03X" : "%08X"
        requestHeader = String(format: format, route.requestCANID)
        responseHeader = String(format: format, route.responseCANID)
    }
}

/// Identifies the transport parser required by an observed protocol.
/// Legacy protocols are classified but their manufacturer-specific exchange is not implemented.
public enum DiagnosticTransportFamily: Equatable {
    case iso15765CAN
    case iso9141
    case kwp2000
    case j1850
    case unsupported

    public init(protocol value: ELMProtocol) {
        switch value {
        case .can11Bit500, .can29Bit500, .can11Bit250, .can29Bit250: self = .iso15765CAN
        case .iso9141: self = .iso9141
        case .kwpSlow, .kwpFast: self = .kwp2000
        case .j1850PWM, .j1850VPW: self = .j1850
        default: self = .unsupported
        }
    }
}
