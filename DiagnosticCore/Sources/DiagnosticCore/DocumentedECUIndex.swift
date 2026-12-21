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
              family: .transmission, name: "TCM", condition: "W05: 2.0L GMET-4 (EC2); только автомобили, включённые в кампанию.", source: w05),
        .init(id: "s20-500", brand: "Fiat / Fiat Professional", model: "500", years: 2012...2015, family: .engine, name: "PCM", condition: "S20; АКПП DF1/DF4, выпуск до 31.10.2014; только участники кампании.", source: "https://static.nhtsa.gov/odi/tsbs/2016/MC-10219779-9999.pdf"),
        .init(id: "m32-abarth", brand: "Abarth", model: "500", years: 2012...2012, family: .engine, name: "PCM", condition: "M32; 1.4 MultiAir Turbo EAF, североамериканский Fiat 500 Abarth; только участники кампании.", source: "https://static.nhtsa.gov/odi/tsbs/2012/SB-10048061-4337.pdf"),
        .init(id: "w62-charger", brand: "Dodge / RAM", model: "Charger", years: 2020...2020, family: .body, name: "BCM", condition: "W62; Police RWD, только участники кампании.", source: "https://static.nhtsa.gov/odi/rcl/2020/RMISC-20V512-1386.pdf"),
        .init(id: "21-031-24-pacifica", brand: "Chrysler", model: "Pacifica", years: 2024...2024, family: .transmission, name: "TCM", condition: "TSB 21-031-24; Северная Америка, 948TE DFH, выпуск до 05.04.2024 включительно.", source: "https://static.nhtsa.gov/odi/tsbs/2024/MC-11001251-0001.pdf"),
        .init(id: "08-068-21-compass", brand: "Jeep", model: "Compass", years: 2019...2020, family: .body, name: "BCM", condition: "TSB 08-068-21; MP/M1/M6, условия TSB/RRT различаются; требуется проверка применимости.", source: "https://static.nhtsa.gov/odi/tsbs/2021/MC-10221224-9999.pdf"),
        .init(id: "br-208-2024", brand: "Peugeot", model: "208", years: 2024...2024, family: .engine, name: "ECM", condition: "Бразилия, MY2024, только автомобили из кампании 23.05.2025.", source: "https://www.media.stellantis.com/br-pt/corporate/press/comunicado-de-recall-modelos-marca-peugeot")
    ]

    public static func references(brand: String, model: String, year: Int?, family: VehicleECUFamily) -> [DocumentedECUReference] {
        guard let year else { return [] }
        return entries.filter { $0.brand == brand && $0.model == model && $0.years.contains(year) && $0.family == family }
    }
}
