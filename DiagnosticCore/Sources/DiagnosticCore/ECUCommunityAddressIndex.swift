import Foundation

/// Community-reported addresses without a verified vehicle variant.
/// Deliberately separate from VerifiedECURoute and the production executor.
public struct ECUCommunityAddressReference: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let family: VehicleECUFamily
    public let requestID: UInt32
    public let responseID: UInt32
    public let source: String
    public var addressSummary: String {
        String(format: "TX %03X / RX %03X", requestID, responseID)
    }
}

public enum ECUCommunityAddressIndex {
    private static let source = "https://github.com/ludwig-v/arduino-psa-diag/blob/master/ECU_LIST.md"
    // Small independently selected set of factual address pairs, not the
    // upstream ECU model database. Source syntax is TX:RX (README).
    private static let psa: [ECUCommunityAddressReference] = [
        .init(id: "psa-inj", name: "Engine management", family: .engine, requestID: 0x6A8, responseID: 0x688, source: source),
        .init(id: "psa-tcm", name: "Transmission", family: .transmission, requestID: 0x6A9, responseID: 0x689, source: source),
        .init(id: "psa-abs", name: "ABS / ESP", family: .abs, requestID: 0x6AD, responseID: 0x68D, source: source),
        .init(id: "psa-bsi", name: "BSI / body electronics", family: .body, requestID: 0x752, responseID: 0x652, source: source),
        .init(id: "psa-srs", name: "Airbag controller", family: .srs, requestID: 0x744, responseID: 0x644, source: source),
        .init(id: "psa-hvac", name: "Climate control", family: .hvac, requestID: 0x76D, responseID: 0x66D, source: source),
        .init(id: "psa-cluster", name: "Instrument cluster", family: .cluster, requestID: 0x75F, responseID: 0x65F, source: source),
        .init(id: "psa-eps", name: "Steering assistance", family: .steering, requestID: 0x6B5, responseID: 0x695, source: source)
    ]

    public static func references(brand: String) -> [ECUCommunityAddressReference] {
        switch brand {
        case "Peugeot", "Citroën": return psa
        default: return []
        }
    }
}
