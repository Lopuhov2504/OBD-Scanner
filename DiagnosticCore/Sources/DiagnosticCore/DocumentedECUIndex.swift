import Foundation

/// Manufacturer document mentions a component in the specified population.
/// This is NOT a route, protocol mapping, or VIN-specific confirmation.
public struct DocumentedECUReference: Equatable, Identifiable {
    public let id: String
    public let brand: String
    public let model: String
    public let years: ClosedRange<Int>
    public let family: VehicleECUFamily
    public let name: String
    public let condition: String
    public let source: String
}

public enum DocumentedECUIndex {
    private static let w05 = "https://static.nhtsa.gov/odi/tsbs/2020/MC-10175111-9999.pdf"
    public static let entries: [DocumentedECUReference] = [
        .init(id: "w05-ga-pcm", brand: "Alfa Romeo", model: "Giulia", years: 2017...2019,
              family: .engine, name: "PCM / ECM", condition: "W05: 2.0L GMET-4 (EC2); только автомобили, включённые в кампанию.", source: w05),
        .init(id: "w05-gu-pcm", brand: "Alfa Romeo", model: "Stelvio", years: 2018...2019,
              family: .engine, name: "PCM / ECM", condition: "W05: 2.0L GMET-4 (EC2); только автомобили, включённые в кампанию.", source: w05),
        .init(id: "w05-ga-tcm", brand: "Alfa Romeo", model: "Giulia", years: 2019...2019,
              family: .transmission, name: "TCM", condition: "W05: 2.0L GMET-4 (EC2); только автомобили, включённые в кампанию.", source: w05),
        .init(id: "w05-gu-tcm", brand: "Alfa Romeo", model: "Stelvio", years: 2019...2019,
              family: .transmission, name: "TCM", condition: "W05: 2.0L GMET-4 (EC2); только автомобили, включённые в кампанию.", source: w05)
    ]

    public static func references(brand: String, model: String, year: Int?, family: VehicleECUFamily) -> [DocumentedECUReference] {
        guard let year else { return [] }
        return entries.filter { $0.brand == brand && $0.model == model && $0.years.contains(year) && $0.family == family }
    }
}
