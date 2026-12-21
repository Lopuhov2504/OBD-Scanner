import Foundation

/// Separates documentary component mentions from route and identification
/// specifications. None of these counters represents physical acceptance.
public struct ECUFactoryCoverage: Equatable {
    public let brand: String
    public let componentReferences: Int
    public let routeReferences: Int
    public let identificationSpecifications: Int

    public static var current: [Self] {
        ReferenceVehicleIndex.brands.map { brand in
            .init(brand: brand,
                componentReferences: DocumentedECUIndex.entries.filter { $0.brand == brand }.count,
                routeReferences: ECURouteEvidenceIndex.production.records.filter { $0.scope.brand == brand }.count,
                identificationSpecifications: ECUIdentificationCatalog.production.entries.filter { $0.scope.brand == brand }.count)
        }
    }
}

/// Read-only readiness check for a single exact route reference. Even a matching
/// document is not a hardware authorization. This type cannot transmit.
public enum ECUFactoryReadiness: Equatable {
    case noDocumentedRoute
    case noIdentificationSpecification
    case hardwareValidationRequired

    public static func assess(scope: VehicleDiagnosticScope, market: String,
                              transmission: String, network: String, protocolValue: ELMProtocol,
                              routes: ECURouteEvidenceIndex = .production,
                              specifications: ECUIdentificationCatalog = .production) -> Self {
        let matches = routes.references(scope: scope, market: market, transmission: transmission,
            network: network, protocolValue: protocolValue)
        guard !matches.isEmpty else { return .noDocumentedRoute }
        let specs = specifications.specifications(scope: scope, protocolValue: protocolValue)
        guard matches.contains(where: { row in
            specs.contains(where: { $0.route == row.route && $0.family == row.family })
        }) else { return .noIdentificationSpecification }
        return .hardwareValidationRequired
    }
}
