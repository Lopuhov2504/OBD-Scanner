import Foundation

public enum ELMProtocol: String, Equatable {
    case automatic = "0"
    case j1850PWM = "1"
    case j1850VPW = "2"
    case iso9141 = "3"
    case kwpSlow = "4"
    case kwpFast = "5"
    case can11Bit500 = "6"
    case can29Bit500 = "7"
    case can11Bit250 = "8"
    case can29Bit250 = "9"
    case j1939 = "A"
    case userCAN1 = "B"
    case userCAN2 = "C"

    public var isStandardOBDCAN: Bool {
        [.can11Bit500, .can29Bit500, .can11Bit250, .can29Bit250].contains(self)
    }

    public var identifierBits: Int? {
        switch self {
        case .can11Bit500, .can11Bit250: return 11
        case .can29Bit500, .can29Bit250: return 29
        default: return nil
        }
    }
}

public enum ELMProtocolObservationError: Error, Equatable {
    case invalidReply
}

/// An ATDPN observation, not proof of header selection or flow-control support.
public struct ELMProtocolObservation: Equatable {
    public let selectedProtocol: ELMProtocol
    public let automaticallySelected: Bool

    public init(reply: String) throws {
        let lines = reply.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty && $0 != "ATDPN" }
        guard lines.count == 1, let value = lines.first else {
            throw ELMProtocolObservationError.invalidReply
        }
        let automatic = value.count == 2 && value.hasPrefix("A")
        let code = automatic ? String(value.dropFirst()) : value
        guard let selected = ELMProtocol(rawValue: code),
              !(automatic && selected == .automatic) else {
            throw ELMProtocolObservationError.invalidReply
        }
        selectedProtocol = selected
        automaticallySelected = automatic
    }
}
