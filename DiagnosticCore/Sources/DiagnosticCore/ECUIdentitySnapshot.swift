import Foundation

/// Results from exactly one scoped ECU route. No values are inferred from other fields.
public struct ECUIdentitySnapshot {
    public let scope: VehicleDiagnosticScope
    public let route: VerifiedECURoute
    public let protocolValue: ELMProtocol
    public private(set) var values: [ECUIdentificationSpec.Field: ECUIdentifierValue] = [:]

    public init(scope: VehicleDiagnosticScope, route: VerifiedECURoute, protocolValue: ELMProtocol) {
        self.scope = scope
        self.route = route
        self.protocolValue = protocolValue
    }

    public mutating func record(spec: ECUIdentificationSpec, value: ECUIdentifierValue,
                                catalog: ECUIdentificationCatalog) throws {
        guard catalog.entries.contains(spec) else { throw ECUIdentificationError.unregisteredSpecification }
        guard spec.scope == scope, spec.route == route else { throw ECUIdentificationError.scopeMismatch }
        guard spec.protocolValue == protocolValue else { throw ECUIdentificationError.protocolMismatch }
        values[spec.field] = value
    }

    public var softwareVersion: ECUIdentifierValue? { values[.softwareVersion] }
    public var hardwareVersion: ECUIdentifierValue? { values[.hardwareVersion] }
    public var manufacturer: ECUIdentifierValue? { values[.manufacturer] }
    public var model: ECUIdentifierValue? { values[.model] }
    public var partNumber: ECUIdentifierValue? { values[.partNumber] }
}
