import Foundation

/// Exact vehicle scope; no wildcard matching or inference from a make/model alone.
public struct VehicleDiagnosticScope: Hashable, Codable {
    public let brand: String
    public let model: String
    public let generation: String
    public let modelYear: Int
    public let engine: String

    public init(brand: String, model: String, generation: String, modelYear: Int, engine: String) {
        self.brand = brand
        self.model = model
        self.generation = generation
        self.modelYear = modelYear
        self.engine = engine
    }

    public var isComplete: Bool {
        (1886...2100).contains(modelYear) &&
        [brand, model, generation, engine].allSatisfy {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

public enum VehicleECUFamily: String, Codable, CaseIterable {
    case engine = "ENGINE"
    case transmission = "TRANSMISSION"
    case abs = "ABS"
    case body = "BODY"
    case cluster = "CLUSTER"
    case srs = "SRS"
    case hvac = "HVAC"
    case steering = "STEERING"
    case other = "OTHER"
}

/// Documented association, not proof of an installed ECU or permission to transmit.
public struct VehicleECUAssociation: Codable, Equatable, Identifiable {
    public let id: String
    public let scope: VehicleDiagnosticScope
    public let family: VehicleECUFamily
    public let ecuName: String
    public let protocolCode: String
    public let evidence: String

    public init(id: String, scope: VehicleDiagnosticScope, family: VehicleECUFamily,
                ecuName: String, protocolCode: String, evidence: String) {
        self.id = id
        self.scope = scope
        self.family = family
        self.ecuName = ecuName
        self.protocolCode = protocolCode
        self.evidence = evidence
    }

    public var diagnosticProtocol: ELMProtocol? { ELMProtocol(rawValue: protocolCode) }
}

public enum VehicleECUIndexError: Error, Equatable {
    case invalidRecord
    case duplicateID(String)
}

public struct VehicleECUIndex {
    public let entries: [VehicleECUAssociation]

    public init(entries: [VehicleECUAssociation]) throws {
        var ids = Set<String>()
        for item in entries {
            guard item.scope.isComplete,
                  ![item.id, item.ecuName, item.evidence].contains(where: {
                      $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  }),
                  let protocolValue = item.diagnosticProtocol,
                  protocolValue != .automatic else { throw VehicleECUIndexError.invalidRecord }
            guard ids.insert(item.id).inserted else { throw VehicleECUIndexError.duplicateID(item.id) }
        }
        self.entries = entries
    }

    public func associations(for scope: VehicleDiagnosticScope, family: VehicleECUFamily) -> [VehicleECUAssociation] {
        guard scope.isComplete else { return [] }
        return entries.filter { $0.scope == scope && $0.family == family }
    }

    // Intentionally empty until independently verified ECU/protocol documentation is available.
    // Generic OBD observations and vehicle model names cannot establish factory ECU associations.
    public static let production = try! VehicleECUIndex(entries: [])
}
