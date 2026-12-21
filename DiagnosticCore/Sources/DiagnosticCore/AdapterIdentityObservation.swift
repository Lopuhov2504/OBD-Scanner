import Foundation

public enum ReportedAdapterFamily: String, Equatable {
    case elm327 = "ELM327"
    case vgate = "Vgate"
    case obdLink = "OBDLink"
    case stn = "STN"
    case unknown = "Unknown"
}

public enum AdapterIdentityObservationError: Error, Equatable {
    case invalidIdentity
}

/// Reported text is not proof of authenticity, hardware model or advanced features.
public struct AdapterIdentityObservation: Equatable {
    public let identity: String
    public let family: ReportedAdapterFamily
    public let protocolObservation: ELMProtocolObservation

    public init(identityReply: String, protocolReply: String) throws {
        let lines = identityReply.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.uppercased() != "ATI" }
        guard lines.count == 1, let identity = lines.first, identity.count <= 128,
              identity.unicodeScalars.allSatisfy({ (32...126).contains(Int($0.value)) }),
              identity.contains(where: { $0.isLetter }),
              !["OK", "ERROR", "NO DATA", "STOPPED", "UNABLE TO CONNECT", "BUS ERROR", "CAN ERROR"].contains(identity.uppercased())
        else { throw AdapterIdentityObservationError.invalidIdentity }
        self.identity = identity
        let words = identity.uppercased().split { !$0.isLetter && !$0.isNumber }
        let families: [ReportedAdapterFamily] = [
            words.contains("VGATE") || words.contains("ICAR") || words.contains("VLINKER") ? .vgate : nil,
            words.contains("OBDLINK") ? .obdLink : nil,
            words.contains(where: { $0.hasPrefix("STN") && $0.dropFirst(3).first?.isNumber == true }) ? .stn : nil,
            words.contains("ELM327") ? .elm327 : nil
        ].compactMap { $0 }
        // Multiple brand claims are ambiguous; never infer a manufacturer from a version alone.
        let brands = families.filter { $0 == .vgate || $0 == .obdLink }
        if brands.count > 1 { family = .unknown }
        else { family = brands.first ?? families.first ?? .unknown }
        protocolObservation = try ELMProtocolObservation(reply: protocolReply)
    }

    /// The inspection commands cannot establish physical addressing or flow control.
    public var verifiedAdvancedCapabilities: AdapterCapabilities? { nil }
}
