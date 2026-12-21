import Foundation

/// A documented example, not a VIN-specific build sheet or ECU compatibility record.
/// Power units are preserved as published; unknown fields remain empty/nil.
public struct ReferencePowertrain: Codable, Equatable, Identifiable {
    public let id: String
    public let brand: String
    public let model: String
    public let generation: String
    public let modelYear: Int?
    public let referenceYear: Int
    public let engine: String
    public let fuel: String
    public let liters: Double?
    public let power: String
    public let transmission: String
    public let trim: String
    public let source: String
}

public enum ReferencePowertrainIndex {
    public static let entries: [ReferencePowertrain] = [
        .init(id: "giulia-2020-20", brand: "Alfa Romeo", model: "Giulia", generation: "952", modelYear: 2020, referenceYear: 2019, engine: "2.0 Turbo", fuel: "Бензин", liters: 2.0, power: "200 HP", transmission: "АКПП", trim: "", source: "https://www.media.stellantis.com/em-en/leasys-archive/press/new-alfa-romeo-giulia-and-stelvio-my2020-driving-experience-reaches-a-whole-new-level-leasys"),
        .init(id: "giulia-2020-22", brand: "Alfa Romeo", model: "Giulia", generation: "952", modelYear: 2020, referenceYear: 2019, engine: "2.2 Turbodiesel", fuel: "Дизель", liters: 2.2, power: "136 HP", transmission: "АКПП", trim: "", source: "https://www.media.stellantis.com/em-en/leasys-archive/press/new-alfa-romeo-giulia-and-stelvio-my2020-driving-experience-reaches-a-whole-new-level-leasys"),
        .init(id: "fiat500-12", brand: "Fiat / Fiat Professional", model: "500", generation: "312", modelYear: nil, referenceYear: 2008, engine: "1.2 FIRE 8V", fuel: "Бензин", liters: 1.242, power: "51 kW (69 PS)", transmission: "", trim: "", source: "https://www.media.stellantis.com/de-de/fiat/press/power-auf-die-sauberste-art-und-weise-1"),
        .init(id: "fiat500-14", brand: "Fiat / Fiat Professional", model: "500", generation: "312", modelYear: nil, referenceYear: 2008, engine: "1.4 16V", fuel: "Бензин", liters: 1.368, power: "73.5 kW (100 PS)", transmission: "", trim: "", source: "https://www.media.stellantis.com/de-de/fiat/press/power-auf-die-sauberste-art-und-weise-1"),
        .init(id: "ypsilon-12", brand: "Lancia", model: "Ypsilon", generation: "312", modelYear: nil, referenceYear: 2015, engine: "1.2", fuel: "Бензин", liters: 1.2, power: "69 HP", transmission: "МКПП", trim: "", source: "https://www.media.stellantis.com/be-nl/lancia/press/lancia-at-the-2015-frankfurt-international-motor-show-1"),
        .init(id: "ypsilon-09", brand: "Lancia", model: "Ypsilon", generation: "312", modelYear: nil, referenceYear: 2015, engine: "0.9 TwinAir Turbo", fuel: "Бензин", liters: 0.9, power: "85 HP", transmission: "Полуавтоматическая", trim: "", source: "https://www.media.stellantis.com/be-nl/lancia/press/lancia-at-the-2015-frankfurt-international-motor-show-1"),
        .init(id: "abarth500-14", brand: "Abarth", model: "500", generation: "312", modelYear: nil, referenceYear: 2009, engine: "1.4 T-Jet", fuel: "Бензин", liters: 1.368, power: "135 bhp", transmission: "МКПП 5", trim: "Standard", source: "https://www.media.stellantis.com/uk-en/abarth/press/abarth-500-rebirth-of-a-legend-press-pack"),
        .init(id: "abarth500-ss", brand: "Abarth", model: "500", generation: "312", modelYear: nil, referenceYear: 2009, engine: "1.4 T-Jet", fuel: "Бензин", liters: 1.368, power: "160 bhp", transmission: "МКПП 5", trim: "esseesse", source: "https://www.media.stellantis.com/uk-en/abarth/press/abarth-500-rebirth-of-a-legend-press-pack"),
        .init(id: "durango-2014-v6", brand: "Dodge / RAM", model: "Durango", generation: "WD", modelYear: 2014, referenceYear: 2013, engine: "3.6 Pentastar V6", fuel: "Бензин / flex-fuel", liters: 3.6, power: "290 hp", transmission: "АКПП 8", trim: "", source: "https://www.prnewswire.com/news-releases/the-new-2014-dodge-durango---the-ultimate-no-compromise-suv-raises-the-bar-for-performance-technology-and-style-in-the-three-row-suv-segment-200447341.html"),
        .init(id: "chrysler300-2014-v6", brand: "Chrysler", model: "300", generation: "LX", modelYear: 2014, referenceYear: 2014, engine: "3.6 Pentastar V6", fuel: "Бензин", liters: 3.6, power: "292 hp", transmission: "АКПП 8", trim: "", source: "https://www.caranddriver.com/chrysler/300/specs/2014/chrysler_300_chrysler-300_2014"),
        .init(id: "wk2-2014-v6", brand: "Jeep", model: "Grand Cherokee", generation: "WK2", modelYear: 2014, referenceYear: 2013, engine: "3.6 Pentastar V6", fuel: "Бензин / flex-fuel", liters: 3.6, power: "290 hp", transmission: "АКПП 8", trim: "", source: "https://www.prnewswire.com/news-releases/jeep-grand-cherokee-the-most-awarded-suv-ever-gets-even-better-for-2014-186774731.html"),
        .init(id: "308-t9-20", brand: "Peugeot", model: "308", generation: "T9", modelYear: nil, referenceYear: 2017, engine: "2.0 BlueHDi", fuel: "Дизель", liters: 2.0, power: "180 KM", transmission: "АКПП EAT8", trim: "", source: "https://www.media.stellantis.com/pl-pl/peugeot/press/nowy-peugeot-308-prezentacja-polskiej-gamy-i-cennikow"),
        .init(id: "308-t9-15", brand: "Peugeot", model: "308", generation: "T9", modelYear: nil, referenceYear: 2017, engine: "1.5 BlueHDi", fuel: "Дизель", liters: 1.5, power: "130 KM", transmission: "АКПП EAT8", trim: "", source: "https://www.media.stellantis.com/pl-pl/peugeot/press/nowy-peugeot-308-prezentacja-polskiej-gamy-i-cennikow"),
        .init(id: "c4-b7-thp", brand: "Citroën", model: "C4", generation: "B7", modelYear: nil, referenceYear: 2014, engine: "e-THP 130", fuel: "Бензин", liters: nil, power: "130 bhp", transmission: "МКПП 6", trim: "", source: "https://www.media.stellantis.com/em-en/citroen/press/the-new-e-thp-130-turbocharged-petrol-engine-the-latest-addition-to-the-puretech-family-powers-the-citroen-c4-into-the-limelight"),
        .init(id: "tonale-130", brand: "Alfa Romeo", model: "Tonale", generation: "Серия 2022", modelYear: nil, referenceYear: 2022, engine: "1.5 Turbo Hybrid", fuel: "Бензин / гибрид", liters: 1.5, power: "130 hp", transmission: "TCT 7", trim: "Super", source: "https://www.media.stellantis.com/em-en/alfa-romeo/press/alfa-romeo-tonale-hybrid-everything-that-energy-moves"),
        .init(id: "tonale-160", brand: "Alfa Romeo", model: "Tonale", generation: "Серия 2022", modelYear: nil, referenceYear: 2022, engine: "1.5 Turbo Hybrid VGT", fuel: "Бензин / гибрид", liters: 1.5, power: "160 hp", transmission: "TCT 7", trim: "Ti", source: "https://www.media.stellantis.com/em-en/alfa-romeo/press/alfa-romeo-tonale-hybrid-everything-that-energy-moves"),
        .init(id: "500x-10", brand: "Fiat / Fiat Professional", model: "500X", generation: "Рестайлинг 2018", modelYear: nil, referenceYear: 2018, engine: "1.0 FireFly Turbo", fuel: "Бензин", liters: 1.0, power: "120 HP", transmission: "МКПП 6", trim: "", source: "https://www.media.stellantis.com/em-en/fiat/press/new-fiat-500x-back-to-the-future-with-new-engines-and-new-technologies"),
        .init(id: "500x-13", brand: "Fiat / Fiat Professional", model: "500X", generation: "Рестайлинг 2018", modelYear: nil, referenceYear: 2018, engine: "1.3 FireFly Turbo", fuel: "Бензин", liters: 1.3, power: "150 HP", transmission: "DCT 6", trim: "", source: "https://www.media.stellantis.com/em-en/fiat/press/new-fiat-500x-back-to-the-future-with-new-engines-and-new-technologies"),
        .init(id: "ypsilon-2024-h", brand: "Lancia", model: "Ypsilon", generation: "Серия 2024", modelYear: nil, referenceYear: 2024, engine: "1.2 Hybrid 48V", fuel: "Бензин / гибрид", liters: 1.2, power: "100 HP", transmission: "e-DCT 6", trim: "Edizione Limitata Cassina", source: "https://www.media.stellantis.com/em-en/lancia/press/now-available-in-italy-new-lancia-ypsilon-edizione-limitata-cassina-with-both-hybrid-and-electric-powertrain"),
        .init(id: "600e-turismo", brand: "Abarth", model: "600e", generation: "Серия 2024", modelYear: nil, referenceYear: 2024, engine: "Электродвигатель", fuel: "Электро", liters: nil, power: "175 kW / 240 HP", transmission: "", trim: "Turismo", source: "https://www.media.stellantis.com/em-en/abarth/press/the-new-abarth-600e-the-most-powerful-abarth-ever-tested-on-the-racetrack-and-ready-for-daily-driving-fun"),
        .init(id: "600e-scorpionissima", brand: "Abarth", model: "600e", generation: "Серия 2024", modelYear: nil, referenceYear: 2024, engine: "Электродвигатель", fuel: "Электро", liters: nil, power: "207 kW / 280 HP", transmission: "", trim: "Scorpionissima", source: "https://www.media.stellantis.com/em-en/abarth/press/the-new-abarth-600e-the-most-powerful-abarth-ever-tested-on-the-racetrack-and-ready-for-daily-driving-fun"),
        .init(id: "hornet-gt-2023", brand: "Dodge / RAM", model: "Hornet", generation: "Серия MY2023", modelYear: 2023, referenceYear: 2023, engine: "2.0 Hurricane4 Turbo", fuel: "Бензин", liters: 2.0, power: "268 horsepower", transmission: "АКПП 9", trim: "GT", source: "https://www.dodge.com/eu-shared/2023/hornet/performance.html"),
        .init(id: "pacifica-2017-v6", brand: "Chrysler", model: "Pacifica", generation: "Серия MY2017", modelYear: 2017, referenceYear: 2017, engine: "3.6 Pentastar V6", fuel: "Бензин", liters: 3.6, power: "287 hp", transmission: "АКПП 9", trim: "", source: "https://www.prnewswire.com/news-releases/all-new-gasoline-powered-2017-chrysler-pacifica-offers-unsurpassed-fuel-economy-greener-ownership-experience-300232571.html"),
        .init(id: "avenger-12", brand: "Jeep", model: "Avenger", generation: "Серия Avenger", modelYear: nil, referenceYear: 2023, engine: "1.2", fuel: "Бензин", liters: 1.2, power: "100 KM", transmission: "МКПП 6", trim: "", source: "https://www.media.stellantis.com/pl-pl/jeep/press/nowy-jeep-avenger-jest-odbiciem-wartosci-marki-takich-jak-wolnosc-przygoda-autentycznosc-i-pasja"),
        .init(id: "208-pt100", brand: "Peugeot", model: "208", generation: "Серия 2019", modelYear: nil, referenceYear: 2019, engine: "1.2 PureTech 100", fuel: "Бензин", liters: 1.2, power: "100 hp", transmission: "EAT8", trim: "", source: "https://www.media.stellantis.com/uk-en/peugeot/press/all-new-peugeot-208-and-e-208-prices-and-specifications-announced"),
        .init(id: "208-e136", brand: "Peugeot", model: "208", generation: "Серия 2019", modelYear: nil, referenceYear: 2019, engine: "Электродвигатель", fuel: "Электро", liters: nil, power: "136 hp", transmission: "", trim: "", source: "https://www.media.stellantis.com/uk-en/peugeot/press/all-new-peugeot-208-and-e-208-prices-and-specifications-announced"),
        .init(id: "c3-83", brand: "Citroën", model: "C3", generation: "Рестайлинг 2020", modelYear: nil, referenceYear: 2020, engine: "PureTech 83", fuel: "Бензин", liters: nil, power: "83 (обозначение версии)", transmission: "МКПП 5", trim: "", source: "https://www.media.stellantis.com/em-en/citroen/press/new-citroen-c3-ever-more-personality-and-comfort"),
        .init(id: "c3-110-m", brand: "Citroën", model: "C3", generation: "Рестайлинг 2020", modelYear: nil, referenceYear: 2020, engine: "PureTech 110", fuel: "Бензин", liters: nil, power: "110 (обозначение версии)", transmission: "МКПП 6", trim: "", source: "https://www.media.stellantis.com/em-en/citroen/press/new-citroen-c3-ever-more-personality-and-comfort"),
        .init(id: "c3-110-a", brand: "Citroën", model: "C3", generation: "Рестайлинг 2020", modelYear: nil, referenceYear: 2020, engine: "PureTech 110", fuel: "Бензин", liters: nil, power: "110 (обозначение версии)", transmission: "EAT6", trim: "", source: "https://www.media.stellantis.com/em-en/citroen/press/new-citroen-c3-ever-more-personality-and-comfort")
    ]

    /// Examples without explicit model-year evidence remain examples, never year matches.
    public static func examples(brand: String, model: String, generation: String, year: Int?) -> [ReferencePowertrain] {
        guard !generation.isEmpty else { return [] }
        return entries.filter {
            $0.brand == brand && $0.model == model && $0.generation == generation &&
            (year == nil || $0.modelYear == nil || $0.modelYear == year)
        }
    }
}
