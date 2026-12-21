import Foundation

/// Standard identifier meanings, not a manufacturer support matrix.
/// These references cannot become executable ECUIdentificationSpec automatically.
public struct UDSIdentificationReference: Identifiable, Equatable {
    public let id: UInt16
    public let meaning: String
    public var display: String { String(format: "%04X", Int(id)) + " · " + meaning }
    public static let source = "https://uds.readthedocs.io/en/latest/pages/knowledge_base/did.html"
    public static let entries: [Self] = [
        .init(id: 0xF187, meaning: "Номер запасной части OEM"),
        .init(id: 0xF188, meaning: "Номер программного обеспечения OEM"),
        .init(id: 0xF189, meaning: "Версия программного обеспечения OEM"),
        .init(id: 0xF18A, meaning: "Идентификатор поставщика системы"),
        .init(id: 0xF191, meaning: "Номер аппаратной части OEM"),
        .init(id: 0xF192, meaning: "Номер аппаратной части поставщика"),
        .init(id: 0xF193, meaning: "Версия аппаратной части поставщика"),
        .init(id: 0xF195, meaning: "Версия программного обеспечения поставщика"),
        .init(id: 0xF197, meaning: "Название системы или тип двигателя")
    ]
}

/// Source-reported variant observation, not an exact production scope.
/// A year from a linked vehicle listing is not a verified model year.
public struct ECUVariantCaptureReference: Identifiable, Equatable {
    public let id: String
    public let brand: String
    public let model: String
    public let variant: String
    public let protocolValue: ELMProtocol
    public let applicationProtocol: String
    public let requestID: UInt32
    public let responseID: UInt32
    public let source: String
    public var summary: String {
        String(format: "TX %08X / RX %08X", requestID, responseID)
            + " · CAN 29-bit 500 кбит/с · " + applicationProtocol
    }
}
public enum ECUVariantCaptureIndex {
    public static let entries: [ECUVariantCaptureReference] = [
        .init(id: "fiat500c-steering-capture", brand: "Fiat / Fiat Professional", model: "500",
              variant: "500C 1.2 MPI 69 л.с. — рулевая колонка",
              protocolValue: .can29Bit500, applicationProtocol: "UDS",
              requestID: 0x18DA30F1, responseID: 0x18DAF130,
              source: "https://github.com/P1kachu/talking-with-cars/blob/master/notes/fiat-500.txt")
    ]
    public static func references(brand: String, model: String) -> [ECUVariantCaptureReference] {
        entries.filter { $0.brand == brand && $0.model == model }
    }
}
