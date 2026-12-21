import Foundation

public struct StandardAdapterCompatibility: Equatable {
    public let standardExchangeObserved: Bool
    public let protocolCode: String
    public let canHeaderDiscoveryCandidate: Bool
    public var factoryDiscoveryVerified: Bool { false }
    public var summary: String {
        if !standardExchangeObserved { return "Стандартный обмен не подтверждён" }
        return canHeaderDiscoveryCandidate
            ? "Стандартный CAN: доступен пробный опрос с заголовками; физическая совместимость не подтверждена."
            : "Стандартный обмен: адресная идентификация ECU не подтверждена."
    }

    public static func assess(_ probe: StandardAdapterProbe) -> Self {
        let value = probe.identity.protocolObservation.selectedProtocol
        let observed = probe.responderCount > 0
        return .init(standardExchangeObserved: observed, protocolCode: value.rawValue,
            canHeaderDiscoveryCandidate: observed && value.isStandardOBDCAN)
    }
}
