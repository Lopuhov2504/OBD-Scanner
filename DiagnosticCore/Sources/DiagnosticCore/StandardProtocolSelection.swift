import Foundation

/// User-selected standard protocol for a fresh connection only.
/// Manual selections use AT M0 and AT TP, not persistent protocol writes.
/// Source: ELM327L DSB, AT command descriptions (TP, M0).
public enum StandardProtocolSelection: String, CaseIterable, Identifiable {
    case automatic = "0", j1850PWM = "1", j1850VPW = "2"
    case iso9141 = "3", kwpSlow = "4", kwpFast = "5"
    case can11Bit500 = "6", can29Bit500 = "7", can11Bit250 = "8", can29Bit250 = "9"

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .automatic: return "Автоматически"
        case .j1850PWM: return "SAE J1850 PWM"
        case .j1850VPW: return "SAE J1850 VPW"
        case .iso9141: return "ISO 9141-2"
        case .kwpSlow: return "ISO 14230 · 5 baud"
        case .kwpFast: return "ISO 14230 · Fast init"
        case .can11Bit500: return "CAN 11-bit · 500 кбит/с"
        case .can29Bit500: return "CAN 29-bit · 500 кбит/с"
        case .can11Bit250: return "CAN 11-bit · 250 кбит/с"
        case .can29Bit250: return "CAN 29-bit · 250 кбит/с"
        }
    }

    public var configurationCommands: [String] {
        self == .automatic ? ["ATSP0"] : ["ATM0", "ATTP" + rawValue]
    }

    public func accepts(_ observation: ELMProtocolObservation) -> Bool {
        guard let actual = Self(rawValue: observation.selectedProtocol.rawValue), actual != .automatic else {
            return false
        }
        return self == .automatic || (actual == self && !observation.automaticallySelected)
    }
}
