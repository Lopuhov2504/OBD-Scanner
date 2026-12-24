import Foundation

/// A document number is never a hardware detection, diagnostic route, or permission to transmit.
public struct DocumentedECUPartReference: Equatable, Identifiable {
    public enum NumberKind: String {
        case supplier, vehicleManufacturer, campaignService, servicePart, recalledEquipment
        public var displayName: String {
            switch self {
            case .supplier: return "Номер поставщика блока"
            case .vehicleManufacturer: return "Номер производителя автомобиля"
            case .campaignService: return "Сервисный номер кампании"
            case .servicePart: return "Сервисная деталь"
            case .recalledEquipment: return "Номер детали из отзыва"
            }
        }
    }

    public enum YearBasis: String {
        case modelYear, catalogPeriod
        public var displayName: String {
            switch self {
            case .modelYear: return "Модельные годы"
            case .catalogPeriod: return "Календарный период каталога, не MY"
            }
        }
    }

    public let id: String
    public let brand: String
    public let model: String
    public let years: ClosedRange<Int>
    public let yearBasis: YearBasis
    public let family: VehicleECUFamily
    public let module: String
    public let number: String
    public let kind: NumberKind
    public let condition: String
    public let source: String
}

public enum DocumentedECUPartIndex {
    public static let entries: [DocumentedECUPartReference] = [
        .init(id: "mito-edc16c39", brand: "Alfa Romeo", model: "MiTo", years: 2008...2015, yearBasis: .catalogPeriod, family: .engine, module: "Bosch EDC16C39", number: "0281015573", kind: .supplier, condition: "955 · 1.6 JTD 85 kW (09.2008–12.2015) или 88 kW (08.2008–12.2015); диапазоны каталога Bosch, не MY.", source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c39-0281015573001/"),
        .init(id: "delta-edc16c39", brand: "Lancia", model: "Delta", years: 2008...2014, yearBasis: .catalogPeriod, family: .engine, module: "Bosch EDC16C39", number: "0281015573", kind: .supplier, condition: "844 · 1.9 MultiJet 140 kW, 08.2008–08.2014; диапазон каталога Bosch, не MY.", source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c39-0281015573001/"),
        .init(id: "500x-u87", brand: "Fiat / Fiat Professional", model: "500X", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU878AA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · FB · 2.4 ED6; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "124-orc-b4b", brand: "Abarth", model: "124 Spider", years: 2017...2020, yearBasis: .modelYear, family: .srs, module: "ORC · Mopar", number: "68332579AA", kind: .recalledEquipment, condition: "B4B / 24E-091: поставляемый ORC для Fiat/Abarth 124 Spider BA; отзыв отдельных деталей, не подтверждение установленного блока и не рекомендация к покупке или замене.", source: "https://static.nhtsa.gov/odi/rcl/2024/RCMN-24E091-7470.pdf#page=1"),
        .init(id: "challenger-u87", brand: "Dodge / RAM", model: "Challenger", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU877AA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · LA · 3.6 ERB; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "charger-u87", brand: "Dodge / RAM", model: "Charger", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU877AA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · LD · 3.6 ERB; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "journey-u87", brand: "Dodge / RAM", model: "Journey", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU873AA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · JC · 2.4 ED3; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "300-u87", brand: "Chrysler", model: "300", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU877AA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · LX · 3.6 ERB; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "pacifica-u87", brand: "Chrysler", model: "Pacifica", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU87AAA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · RU · 3.6 ERC/ERF; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "pacifica-hybrid-u87", brand: "Chrysler", model: "Pacifica", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU87GAA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · RU · 3.6 Hybrid EH3; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "renegade-u87", brand: "Jeep", model: "Renegade", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU878AA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · BU · 2.4 ED6; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "wrangler-v6-u87", brand: "Jeep", model: "Wrangler", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU87FAA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · JL · 3.6 ERC; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "wrangler-turbo-u87", brand: "Jeep", model: "Wrangler", years: 2018...2018, yearBasis: .modelYear, family: .engine, module: "PCM", number: "CSBKU87HAA", kind: .campaignService, condition: "U87 / 18V-524 · MY2018 · JL · 2.0 EC3; применимо только к включённым в кампанию автомобилям. Общий диапазон производства кампании 30.08.2017–27.06.2018. Не номер заводской установки.", source: "https://static.nhtsa.gov/odi/rcl/2018/RCRIT-18V524-2968.pdf#page=4"),
        .init(id: "wk-pcm-tsb", brand: "Jeep", model: "Grand Cherokee", years: 2016...2017, yearBasis: .modelYear, family: .engine, module: "PCM", number: "68243322AB", kind: .servicePart, condition: "TSB 18-052-17 Rev. A, WK, EMEA, 5.7 EZH и NB6; выпуск 22.12.2015–09.05.2017; указан как сервисная деталь в бюллетене, не доказательство заводской установки.", source: "https://static.nhtsa.gov/odi/tsbs/2017/MC-10219912-9999.pdf#page=1"),
        .init(id: "207-bosch", brand: "Peugeot", model: "207", years: 2006...2010, yearBasis: .catalogPeriod, family: .engine, module: "Bosch EDC16C34", number: "0281012465", kind: .supplier, condition: "A7 · 1.6 HDi 80 kW, 05.2006–04.2010; диапазон каталога Bosch, не MY.", source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c34-0281012465001/"),
        .init(id: "207-oem", brand: "Peugeot", model: "207", years: 2006...2010, yearBasis: .catalogPeriod, family: .engine, module: "Bosch EDC16C34", number: "1940 VS", kind: .vehicleManufacturer, condition: "A7 · 1.6 HDi 80 kW, 05.2006–04.2010; номер производителя автомобиля из каталога Bosch, не MY.", source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c34-0281012465001/"),
        .init(id: "c3-bosch", brand: "Citroën", model: "C3", years: 2005...2009, yearBasis: .catalogPeriod, family: .engine, module: "Bosch EDC16C34", number: "0281012621", kind: .supplier, condition: "A31 · 1.4 HDi 50 kW, 09.2005–09.2009; диапазон каталога Bosch, не MY.", source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c34-0281012621001/"),
        .init(id: "c3-oem", brand: "Citroën", model: "C3", years: 2005...2009, yearBasis: .catalogPeriod, family: .engine, module: "Bosch EDC16C34", number: "1939 XW", kind: .vehicleManufacturer, condition: "A31 · 1.4 HDi 50 kW, 09.2005–09.2009; номер производителя автомобиля из каталога Bosch, не MY.", source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c34-0281012621001/")
    ]

    /// Exact brand/model/family and a reference year only; catalog dates are not model years.
    public static func references(brand: String, model: String, year: Int?, family: VehicleECUFamily) -> [DocumentedECUPartReference] {
        guard let year else { return [] }
        return entries.filter { $0.brand == brand && $0.model == model && $0.family == family && $0.years.contains(year) }
    }

    /// Keep leading zeros; ignore ASCII spaces and ASCII letter case only.
    /// No substring, fuzzy, Unicode-confusable, or numeric-conversion matching.
    public static func normalizedNumber(_ text: String) -> String? {
        guard text.utf8.count <= 64 else { return nil }
        var result: [UInt8] = []
        for byte in text.utf8 {
            switch byte {
            case 32: continue
            case 48...57, 65...90: result.append(byte)
            case 97...122: result.append(byte - 32)
            default: return nil
            }
        }
        guard (6...24).contains(result.count) else { return nil }
        return String(bytes: result, encoding: .ascii)
    }

    /// Match only within the references already scoped by the caller.
    /// Results are document mentions, not an installed-part or compatibility check.
    public static func matches(_ text: String, within scoped: [DocumentedECUPartReference]) -> [DocumentedECUPartReference] {
        guard let target = normalizedNumber(text) else { return [] }
        return scoped.filter { normalizedNumber($0.number) == target }
    }
}
