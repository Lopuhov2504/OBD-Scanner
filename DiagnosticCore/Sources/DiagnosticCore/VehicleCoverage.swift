import Foundation

/// Independent coverage tracking for a multi-brand diagnostic application.
/// Contains no third-party vehicle records, ECU addresses, or commands.
public struct VehicleCoverage: Codable, Equatable, Identifiable {
    public let id: String
    public let brand: String
    public let model: String
    public let generation: String?
    public let modelYear: Int?
    public let variant: String?
    public let ecu: String?
    public let capability: String?
    public let status: CoverageStatus

    public init(id: String, brand: String, model: String, generation: String? = nil,
                modelYear: Int? = nil, variant: String? = nil, ecu: String? = nil,
                capability: String? = nil, status: CoverageStatus = .referenceListed) {
        self.id = id
        self.brand = brand
        self.model = model
        self.generation = generation
        self.modelYear = modelYear
        self.variant = variant
        self.ecu = ecu
        self.capability = capability
        self.status = status
    }
}

public enum CoverageStatus: String, Codable, CaseIterable {
    case referenceListed
    case specified
    case implemented
    case simulatorTested
    case vehicleTested
}

/// Never interpret reference-listing as proof of functionality.
public enum CoverageReport {
    public static func testedCount(_ entries: [VehicleCoverage]) -> Int {
        entries.filter { $0.status == .vehicleTested }.count
    }

    public static func summary(_ entries: [VehicleCoverage]) -> [CoverageStatus: Int] {
        var counts: [CoverageStatus: Int] = [:]
        for entry in entries {
            counts[entry.status, default: 0] += 1
        }
        return counts
    }
}
