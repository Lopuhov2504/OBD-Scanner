import Foundation

/// Validates our independently authored coverage catalog before displaying it as supported.
/// Reference-listed entries must never be shown as vehicle-tested.
public enum CoverageCatalogError: Error, Equatable {
    case emptyIdentifier
    case emptyBrand
    case emptyModel
    case duplicateIdentifier(String)
    case invalidModelYear(Int)
}

public struct CoverageCatalog {
    public let entries: [VehicleCoverage]

    public init(entries: [VehicleCoverage]) throws {
        var ids = Set<String>()
        for entry in entries {
            guard !entry.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CoverageCatalogError.emptyIdentifier
            }
            guard !entry.brand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CoverageCatalogError.emptyBrand
            }
            guard !entry.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CoverageCatalogError.emptyModel
            }
            guard ids.insert(entry.id).inserted else {
                throw CoverageCatalogError.duplicateIdentifier(entry.id)
            }
            if let year = entry.modelYear, !(1886...2100).contains(year) {
                throw CoverageCatalogError.invalidModelYear(year)
            }
        }
        self.entries = entries
    }

    public func vehicles(for brand: String) -> [VehicleCoverage] {
        entries.filter { $0.brand.compare(brand, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    public var brands: [String] {
        Array(Set(entries.map(\.brand))).sorted()
    }

    /// Only actual on-vehicle tests count as verified support.
    public var verified: [VehicleCoverage] {
        entries.filter { $0.status == .vehicleTested }
    }
}
