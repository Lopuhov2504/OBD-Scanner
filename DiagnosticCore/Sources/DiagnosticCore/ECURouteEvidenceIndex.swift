import Foundation

/// A reference record is not a permission to send a diagnostic command.
public struct ECURouteEvidenceRecord: Equatable, Identifiable {
    public let id: String
    public let scope: VehicleDiagnosticScope
    public let family: VehicleECUFamily
    public let route: VerifiedECURoute
    public let protocolValue: ELMProtocol
    public let market: String
    public let transmission: String
    public let network: String
    public let source: String
    public init(id: String, scope: VehicleDiagnosticScope, family: VehicleECUFamily,
                route: VerifiedECURoute, protocolValue: ELMProtocol,
                market: String, transmission: String, network: String, source: String) {
        self.id = id
        self.scope = scope
        self.family = family
        self.route = route
        self.protocolValue = protocolValue
        self.market = market
        self.transmission = transmission
        self.network = network
        self.source = source
    }
}

public enum ECURouteEvidenceError: Error, Equatable { case invalidRecord, duplicateID, ambiguousAddress }

public struct ECURouteEvidenceIndex {
    public static let brands = ["Alfa Romeo", "Fiat", "Lancia", "Abarth", "Dodge", "Chrysler", "Jeep", "Peugeot", "Citroën"]
    public let records: [ECURouteEvidenceRecord]
    public init(records: [ECURouteEvidenceRecord]) throws {
        var ids = Set<String>()
        for (index, row) in records.enumerated() {
            guard row.scope.isComplete, row.route.brand == row.scope.brand, row.route.model == row.scope.model,
                  let bits = row.protocolValue.identifierBits,
                  row.route.requestCANID <= (bits == 11 ? 0x7FF : 0x1FFFFFFF),
                  row.route.responseCANID <= (bits == 11 ? 0x7FF : 0x1FFFFFFF),
                  [row.id, row.market, row.transmission, row.network, row.source].allSatisfy({
                      !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  }) else { throw ECURouteEvidenceError.invalidRecord }
            _ = try VerifiedECURouteCatalog(routes: [row.route])
            guard ids.insert(row.id).inserted else { throw ECURouteEvidenceError.duplicateID }
            guard !records.prefix(index).contains(where: {
                $0.scope == row.scope && $0.market == row.market && $0.transmission == row.transmission &&
                $0.network == row.network && $0.protocolValue == row.protocolValue &&
                ($0.route.responseCANID == row.route.responseCANID || $0.route.requestCANID == row.route.requestCANID)
            }) else { throw ECURouteEvidenceError.ambiguousAddress }
        }
        self.records = records
    }
    public func references(scope: VehicleDiagnosticScope, market: String, transmission: String,
                           network: String, protocolValue: ELMProtocol) -> [ECURouteEvidenceRecord] {
        records.filter { $0.scope == scope && $0.market == market && $0.transmission == transmission &&
            $0.network == network && $0.protocolValue == protocolValue }
    }
    public var coverage: [String: Int] {
        Dictionary(uniqueKeysWithValues: Self.brands.map { brand in
            (brand, records.filter { $0.scope.brand == brand }.count)
        })
    }
    public static let production = try! ECURouteEvidenceIndex(records: [])
}
