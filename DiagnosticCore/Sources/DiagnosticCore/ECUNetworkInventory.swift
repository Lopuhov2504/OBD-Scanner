import Foundation

/// Documented network descriptors are reference-only. No pin switching,
/// gateway authentication, bus probing or diagnostic session changes.
public struct ECUNetworkReference: Equatable, Identifiable {
    public enum Access: String { case standardOBD, additionalNetwork, gatewayMediated, restricted, unknown }
    public let id: String
    public let scope: VehicleDiagnosticScope
    public let market: String
    public let transmission: String
    public let name: String
    public let access: Access
    public let source: String
    public init(id: String, scope: VehicleDiagnosticScope, market: String, transmission: String,
                name: String, access: Access, source: String) {
        self.id = id
        self.scope = scope
        self.market = market
        self.transmission = transmission
        self.name = name
        self.access = access
        self.source = source
    }
}

public struct ECUNetworkInventory {
    public let entries: [ECUNetworkReference]
    public init(entries: [ECUNetworkReference]) throws {
        var ids = Set<String>()
        for entry in entries {
            guard entry.scope.isComplete, [entry.id, entry.market, entry.transmission, entry.name, entry.source].allSatisfy({
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) else { throw ECURouteEvidenceError.invalidRecord }
            guard ids.insert(entry.id).inserted else { throw ECURouteEvidenceError.duplicateID }
        }
        self.entries = entries
    }
    public func references(scope: VehicleDiagnosticScope, market: String, transmission: String) -> [ECUNetworkReference] {
        entries.filter { $0.scope == scope && $0.market == market && $0.transmission == transmission }
    }
    public static let production = try! ECUNetworkInventory(entries: [])
}
