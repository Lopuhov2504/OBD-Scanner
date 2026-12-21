import Foundation

/// A documented reference window, not exhaustive production dates or ECU compatibility.
/// Calendar and model years can differ by market; manual selection is always possible.
public struct ReferenceGeneration: Codable, Equatable, Identifiable {
    public let brand: String
    public let model: String
    public let code: String
    public let firstReferenceYear: Int
    public let lastReferenceYear: Int
    public let source: String
    public var id: String { [brand, model, code].joined(separator: "|") }
    public var years: [Int] {
        guard firstReferenceYear >= 1886, lastReferenceYear <= 2100,
              firstReferenceYear <= lastReferenceYear else { return [] }
        return Array(firstReferenceYear...lastReferenceYear)
    }
}

public enum ReferenceGenerationIndex {
    public static let entries: [ReferenceGeneration] = [
        .init(brand: "Alfa Romeo", model: "Giulia", code: "952", firstReferenceYear: 2018, lastReferenceYear: 2022, source: "https://tuynder.com/car-parts/14059311/"),
        .init(brand: "Fiat / Fiat Professional", model: "500", code: "312", firstReferenceYear: 2008, lastReferenceYear: 2009, source: "https://aic-germany.de/en/product-catalogue/5502"),
        .init(brand: "Lancia", model: "Ypsilon", code: "312", firstReferenceYear: 2017, lastReferenceYear: 2017, source: "https://autoradars.pl/en/engines/312"),
        .init(brand: "Abarth", model: "500", code: "312", firstReferenceYear: 2009, lastReferenceYear: 2009, source: "https://qualitytested.it/ru/app/src-cod/?src=FAA-004JM"),
        .init(brand: "Dodge / RAM", model: "Durango", code: "WD", firstReferenceYear: 2011, lastReferenceYear: 2017, source: "https://www.govinfo.gov/content/pkg/FR-2019-05-13/html/2019-09751.htm"),
        .init(brand: "Dodge / RAM", model: "Durango", code: "HB", firstReferenceYear: 2004, lastReferenceYear: 2009, source: "https://www.govinfo.gov/content/pkg/FR-2019-05-13/html/2019-09751.htm"),
        .init(brand: "Chrysler", model: "300", code: "LX", firstReferenceYear: 2012, lastReferenceYear: 2017, source: "https://www.govinfo.gov/content/pkg/FR-2019-05-13/html/2019-09751.htm"),
        .init(brand: "Jeep", model: "Wrangler", code: "JK", firstReferenceYear: 2007, lastReferenceYear: 2017, source: "https://www.govinfo.gov/content/pkg/FR-2019-05-13/html/2019-09751.htm"),
        .init(brand: "Jeep", model: "Grand Cherokee", code: "WK2", firstReferenceYear: 2011, lastReferenceYear: 2021, source: "https://en.wikipedia.org/wiki/Jeep_Grand_Cherokee"),
        .init(brand: "Peugeot", model: "308", code: "T7", firstReferenceYear: 2008, lastReferenceYear: 2014, source: "https://www.azfilter.jp/catalogue/31364"),
        .init(brand: "Peugeot", model: "308", code: "T9", firstReferenceYear: 2014, lastReferenceYear: 2020, source: "https://www.azfilter.jp/catalogue/31364"),
        .init(brand: "Citroën", model: "C4", code: "B7", firstReferenceYear: 2011, lastReferenceYear: 2017, source: "https://www.autoexpress.co.uk/citroen/c4/95577/used-citroen-c4-review")
    ]

    public static func generations(brand: String, model: String) -> [ReferenceGeneration] {
        entries.filter { $0.brand == brand && $0.model == model }
            .sorted { $0.firstReferenceYear < $1.firstReferenceYear }
    }

    public static func referenceYears(brand: String, model: String, code: String) -> [Int] {
        generations(brand: brand, model: model).first { $0.code == code }?.years ?? []
    }
}
