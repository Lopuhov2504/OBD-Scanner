import Foundation

public enum ECUProtocolEvidence {
    public static func observedCAN(protocolCode: String, responder: StandardOBDResponder) -> ELMProtocol? {
        guard let value = ELMProtocol(rawValue: protocolCode),
              value.isStandardOBDCAN, value.identifierBits == responder.identifierBits else { return nil }
        return value
    }
    public static func summary(protocolCode: String, responder: StandardOBDResponder) -> String {
        guard let value = observedCAN(protocolCode: protocolCode, responder: responder) else {
            return "Транспорт ответа не подтверждён"
        }
        let speed = value == .can11Bit500 || value == .can29Bit500 ? 500 : 250
        return "Наблюдаемый стандартный CAN: \(responder.identifierBits)-bit, \(speed) кбит/с (код ELM \(value.rawValue))"
    }
}
