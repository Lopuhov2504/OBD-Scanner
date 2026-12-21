import Foundation

public struct ECUDiscoveryHistoryEntry: Codable, Equatable, Identifiable {
    public let id: UUID
    public let capturedAt: Date
    public let scope: VehicleDiagnosticScope?
    public let report: StandardECUDiscoveryReport
}

public enum ECUDiscoveryHistoryError: Error { case invalidData }

/// Stores only user-saved standard discovery results, never VIN or adapter identifiers.
/// Historical entries must not be used as evidence for the current transport session.
public struct ECUDiscoveryHistory {
    public static let limit = 20
    private static let byteLimit = 512 * 1024
    public private(set) var entries: [ECUDiscoveryHistoryEntry]
    private struct Envelope: Codable {
        let version: Int
        let entries: [ECUDiscoveryHistoryEntry]
    }

    public init(data: Data = Data()) throws {
        if data.isEmpty { entries = []; return }
        guard data.count <= Self.byteLimit else { throw ECUDiscoveryHistoryError.invalidData }
        let decoded = try JSONDecoder().decode(Envelope.self, from: data)
        guard decoded.version == 1, decoded.entries.count <= Self.limit,
              Set(decoded.entries.map(\.id)).count == decoded.entries.count,
              decoded.entries.allSatisfy({ Self.valid($0.report) &&
                  $0.capturedAt.timeIntervalSinceReferenceDate.isFinite &&
                  ($0.scope?.isComplete ?? true) }) else {
            throw ECUDiscoveryHistoryError.invalidData
        }
        entries = decoded.entries
    }

    public mutating func append(report: StandardECUDiscoveryReport, scope: VehicleDiagnosticScope?,
                                capturedAt: Date) throws {
        guard Self.valid(report), capturedAt.timeIntervalSinceReferenceDate.isFinite,
              scope?.isComplete ?? true else { throw ECUDiscoveryHistoryError.invalidData }
        entries.append(.init(id: UUID(), capturedAt: capturedAt, scope: scope, report: report))
        if entries.count > Self.limit { entries.removeFirst(entries.count - Self.limit) }
    }

    public func encoded() throws -> Data {
        let data = try JSONEncoder().encode(Envelope(version: 1, entries: entries))
        guard data.count <= Self.byteLimit else { throw ECUDiscoveryHistoryError.invalidData }
        return data
    }

    private static func valid(_ report: StandardECUDiscoveryReport) -> Bool {
        guard let value = ELMProtocol(rawValue: report.protocolCode) else { return false }
        if let count = report.headerlessReplyCount {
            return report.responders.isEmpty && (1...256).contains(count) && LegacyOBDExchange.supports(value)
        }
        guard let bits = value.identifierBits, !report.responders.isEmpty,
              report.responders.count <= 256,
              Set(report.responders.map(\.identifier)).count == report.responders.count else { return false }
        return report.responders.allSatisfy { row in
            let standardAddress = bits == 11 ? (0x7E8...0x7EF).contains(row.identifier)
                : (row.identifier & 0xFFFFFF00) == 0x18DAF100
            return standardAddress && row.identifierBits == bits &&
                row.supportedPIDs.count <= 32 && Set(row.supportedPIDs).count == row.supportedPIDs.count &&
                row.supportedPIDs.allSatisfy { (1...32).contains($0) }
        }
    }
}
