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
        .init(brand: "Citroën", model: "C4", code: "B7", firstReferenceYear: 2011, lastReferenceYear: 2017, source: "https://www.autoexpress.co.uk/citroen/c4/95577/used-citroen-c4-review"),
        .init(brand: "Alfa Romeo", model: "Tonale", code: "Серия 2022", firstReferenceYear: 2022, lastReferenceYear: 2022, source: "https://www.media.stellantis.com/em-en/alfa-romeo/press/alfa-romeo-tonale-hybrid-everything-that-energy-moves"),
        .init(brand: "Fiat / Fiat Professional", model: "500X", code: "Рестайлинг 2018", firstReferenceYear: 2018, lastReferenceYear: 2018, source: "https://www.media.stellantis.com/em-en/fiat/press/new-fiat-500x-back-to-the-future-with-new-engines-and-new-technologies"),
        .init(brand: "Lancia", model: "Ypsilon", code: "Серия 2024", firstReferenceYear: 2024, lastReferenceYear: 2024, source: "https://www.media.stellantis.com/em-en/lancia/press/now-available-in-italy-new-lancia-ypsilon-edizione-limitata-cassina-with-both-hybrid-and-electric-powertrain"),
        .init(brand: "Abarth", model: "600e", code: "Серия 2024", firstReferenceYear: 2024, lastReferenceYear: 2024, source: "https://www.media.stellantis.com/em-en/abarth/press/the-new-abarth-600e-the-most-powerful-abarth-ever-tested-on-the-racetrack-and-ready-for-daily-driving-fun"),
        .init(brand: "Dodge / RAM", model: "Hornet", code: "Серия MY2023", firstReferenceYear: 2023, lastReferenceYear: 2023, source: "https://www.dodge.com/eu-shared/2023/hornet/performance.html"),
        .init(brand: "Chrysler", model: "Pacifica", code: "Серия MY2017", firstReferenceYear: 2017, lastReferenceYear: 2017, source: "https://www.prnewswire.com/news-releases/all-new-gasoline-powered-2017-chrysler-pacifica-offers-unsurpassed-fuel-economy-greener-ownership-experience-300232571.html"),
        .init(brand: "Jeep", model: "Avenger", code: "Серия Avenger", firstReferenceYear: 2023, lastReferenceYear: 2023, source: "https://www.media.stellantis.com/pl-pl/jeep/press/nowy-jeep-avenger-jest-odbiciem-wartosci-marki-takich-jak-wolnosc-przygoda-autentycznosc-i-pasja"),
        .init(brand: "Peugeot", model: "208", code: "Серия 2019", firstReferenceYear: 2019, lastReferenceYear: 2019, source: "https://www.media.stellantis.com/uk-en/peugeot/press/all-new-peugeot-208-and-e-208-prices-and-specifications-announced"),
        .init(brand: "Citroën", model: "C3", code: "Рестайлинг 2020", firstReferenceYear: 2020, lastReferenceYear: 2020, source: "https://www.media.stellantis.com/em-en/citroen/press/new-citroen-c3-ever-more-personality-and-comfort"),
        .init(brand: "Alfa Romeo", model: "Stelvio", code: "First Edition", firstReferenceYear: 2017, lastReferenceYear: 2017, source: "https://www.media.stellantis.com/em-en/alfa-romeo/press/orders-open-for-alfa-romeo-stelvio-first-edition"),
        .init(brand: "Abarth", model: "124 Spider", code: "Серия 2016", firstReferenceYear: 2016, lastReferenceYear: 2016, source: "https://www.media.stellantis.com/em-en/abarth/press/abarth-at-the-2016-geneva-international-motor-show"),
        .init(brand: "Fiat / Fiat Professional", model: "Panda", code: "Hybrid Launch Edition", firstReferenceYear: 2020, lastReferenceYear: 2020, source: "https://www.media.stellantis.com/em-en/fiat/press/fiat-500-and-fiat-panda-hybrid-the-hybrid-according-to-fiat"),
        .init(brand: "Jeep", model: "Renegade", code: "Франция 2014", firstReferenceYear: 2014, lastReferenceYear: 2014, source: "https://www.media.stellantis.com/uploads/fr/FR/2014/JEEP/COMMUNIQUES/140805_J_CP7_Gamme_et_Tarifs_Renegade.pdf#page=4"),
        .init(brand: "Peugeot", model: "3008", code: "Великобритания 2023", firstReferenceYear: 2023, lastReferenceYear: 2023, source: "https://www.media.stellantis.com/uploads/uk/model-pricelist/peugeot3008pricespecapr23-6455a65377d74.pdf#page=11"),
        .init(brand: "Citroën", model: "C5 Aircross", code: "Великобритания 2022", firstReferenceYear: 2022, lastReferenceYear: 2022, source: "https://www.media.stellantis.com/uploads/uk/model-pricelist/citroencarpricelistaug22-63049d5352060.pdf#page=34"),
        .init(brand: "Dodge / RAM", model: "Charger", code: "LD", firstReferenceYear: 2014, lastReferenceYear: 2014, source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148601-9999.pdf"),
        .init(brand: "Dodge / RAM", model: "RAM 1500", code: "DS", firstReferenceYear: 2014, lastReferenceYear: 2014, source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148601-9999.pdf"),
        .init(brand: "Jeep", model: "Cherokee", code: "KL", firstReferenceYear: 2015, lastReferenceYear: 2015, source: "https://static.nhtsa.gov/odi/tsbs/2014/MC-10218194-9999.pdf"),
        .init(brand: "Chrysler", model: "200", code: "UF", firstReferenceYear: 2015, lastReferenceYear: 2015, source: "https://static.nhtsa.gov/odi/tsbs/2014/MC-10218194-9999.pdf"),
        .init(brand: "Alfa Romeo", model: "4C", code: "Серия 2013", firstReferenceYear: 2013, lastReferenceYear: 2013, source: "https://www.media.stellantis.com/uploads/em/2013/ALFA_ROMEO/Schede_tecniche/130916_AR_4C_techspec.pdf#page=1"),
        .init(brand: "Fiat / Fiat Professional", model: "Tipo", code: "Франция 2020", firstReferenceYear: 2020, lastReferenceYear: 2020, source: "https://www.media.stellantis.com/uploads/fr/attachment/tarifpublicnouvellefiattipo5p_swau26novembre2020-5fc4db1420525.pdf#page=6"),
        .init(brand: "Lancia", model: "Delta", code: "Германия 2008", firstReferenceYear: 2008, lastReferenceYear: 2008, source: "https://www.media.stellantis.com/de-de/lancia/press/neuer-lancia-delta-mit-attraktiven-preisen-spektrum-reicht-von-19-990-bis-30-200-euro-flexible-finanzierungs-und-leasingangebote"),
        .init(brand: "Abarth", model: "595", code: "Серия 2016", firstReferenceYear: 2016, lastReferenceYear: 2016, source: "https://www.media.stellantis.com/em-en/abarth/press/the-new-595-line-up-even-more-abarth"),
        .init(brand: "Dodge / RAM", model: "Grand Caravan", code: "RT", firstReferenceYear: 2014, lastReferenceYear: 2014, source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10216145-9999.pdf#page=1"),
        .init(brand: "Dodge / RAM", model: "Journey", code: "JC", firstReferenceYear: 2014, lastReferenceYear: 2014, source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10216145-9999.pdf#page=1"),
        .init(brand: "Chrysler", model: "Town & Country", code: "RT", firstReferenceYear: 2014, lastReferenceYear: 2014, source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10216145-9999.pdf#page=1"),
        .init(brand: "Jeep", model: "Compass", code: "MK", firstReferenceYear: 2016, lastReferenceYear: 2016, source: "https://static.nhtsa.gov/odi/tsbs/2016/MC-10224668-9999.pdf#page=1"),
        .init(brand: "Jeep", model: "Patriot", code: "MK", firstReferenceYear: 2016, lastReferenceYear: 2016, source: "https://static.nhtsa.gov/odi/tsbs/2016/MC-10224668-9999.pdf#page=1"),
        .init(brand: "Peugeot", model: "Rifter", code: "Серия 2018", firstReferenceYear: 2018, lastReferenceYear: 2018, source: "https://www.media.stellantis.com/em-en/peugeot/press/new-peugeot-rifter-action"),
        .init(brand: "Citroën", model: "Berlingo", code: "Van 2018", firstReferenceYear: 2018, lastReferenceYear: 2018, source: "https://www.media.stellantis.com/em-en/citroen/press/new-citroen-berlingo-van-designed-for-all-uses-and-dedicated-to-comfort"),
        .init(brand: "Alfa Romeo", model: "Junior", code: "Италия 2024", firstReferenceYear: 2024, lastReferenceYear: 2024, source: "https://www.media.stellantis.com/uploads/it/model-pricelist/alfaromeojuniorlistinodel10maggio2024-6642349a6250e.pdf#page=10"),
        .init(brand: "Fiat / Fiat Professional", model: "Grande Panda", code: "Серия 2025", firstReferenceYear: 2025, lastReferenceYear: 2025, source: "https://www.media.stellantis.com/em-en/fiat/press/three-powertrains-one-icon-fiat-introduces-the-third-version-of-grande-panda-the-petrol-model-joins-the-hybrid-and-electric"),
        .init(brand: "Lancia", model: "Thema", code: "Серия 2011", firstReferenceYear: 2011, lastReferenceYear: 2011, source: "https://www.media.stellantis.com/nl-nl/lancia/press/lancia-op-de-autorai-2011"),
        .init(brand: "Abarth", model: "695", code: "MY2022", firstReferenceYear: 2022, lastReferenceYear: 2022, source: "https://www.media.stellantis.com/uploads/de/model-document/abarth_preisliste_595_695_my22_web-623303df440b6.pdf#page=2"),
        .init(brand: "Dodge / RAM", model: "Challenger", code: "LC", firstReferenceYear: 2014, lastReferenceYear: 2014, source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10159949-9999.pdf#page=1"),
        .init(brand: "Chrysler", model: "Voyager", code: "RU", firstReferenceYear: 2021, lastReferenceYear: 2021, source: "https://static.nhtsa.gov/odi/tsbs/2021/MC-10190680-9999.pdf#page=1"),
        .init(brand: "Jeep", model: "Gladiator", code: "Серия MY2020", firstReferenceYear: 2020, lastReferenceYear: 2020, source: "https://www.media.stellantis.com/em-en/jeep/press/all-new-2020-jeep-gladiator-the-most-capable-jeep-truck-ever"),
        .init(brand: "Peugeot", model: "408", code: "Великобритания 2023", firstReferenceYear: 2023, lastReferenceYear: 2023, source: "https://www.media.stellantis.com/uploads/uk/model-pricelist/peugeot408pricespecapr23-6455a509ae957.pdf#page=27"),
        .init(brand: "Citroën", model: "C5 X", code: "Великобритания 2022", firstReferenceYear: 2022, lastReferenceYear: 2022, source: "https://www.media.stellantis.com/uploads/uk/model-pricelist/citroencarpricelistaug22-63049d5352060.pdf#page=41"),
        .init(brand: "Alfa Romeo", model: "Giulietta", code: "MY2016", firstReferenceYear: 2016, lastReferenceYear: 2016, source: "https://www.media.stellantis.com/uploads/it/2016/ALFA-ROMEO/Listini/160601_Alfa_Romeo_Giulietta_Listino.pdf#page=2"),
        .init(brand: "Fiat / Fiat Professional", model: "500L", code: "BF", firstReferenceYear: 2015, lastReferenceYear: 2015, source: "https://static.nhtsa.gov/odi/rcl/2017/RMISC-17V192-0394.pdf#page=1"),
        .init(brand: "Lancia", model: "Voyager", code: "Германия 2013", firstReferenceYear: 2013, lastReferenceYear: 2013, source: "https://www.media.stellantis.com/de-de/lancia/press/lancia-auf-der-65-internationalen-automobilausstellung-in-frankfurt-2013"),
        .init(brand: "Abarth", model: "500e", code: "Великобритания 2023", firstReferenceYear: 2023, lastReferenceYear: 2023, source: "https://www.media.stellantis.com/uk-en/abarth/press/all-new-abarth-500e-on-display-at-goodwood-festival-of-speed"),
        .init(brand: "Dodge / RAM", model: "Dart", code: "PF", firstReferenceYear: 2013, lastReferenceYear: 2015, source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148602-9999.pdf#page=1"),
        .init(brand: "Chrysler", model: "PT Cruiser", code: "PT", firstReferenceYear: 2004, lastReferenceYear: 2010, source: "https://static.nhtsa.gov/odi/tsbs/2013/MC-10188643-9999.pdf#page=1"),
        .init(brand: "Jeep", model: "Wrangler", code: "JL", firstReferenceYear: 2018, lastReferenceYear: 2018, source: "https://static.nhtsa.gov/odi/tsbs/2021/MC-10221200-9999.pdf#page=1"),
        .init(brand: "Peugeot", model: "2008", code: "Польша 2023", firstReferenceYear: 2023, lastReferenceYear: 2023, source: "https://www.media.stellantis.com/uploads/pl/attachment/5818/cenniknowypeugeot2008-64942c985f7a3.pdf#page=20"),
        .init(brand: "Citroën", model: "C3 Aircross", code: "Польша 2021", firstReferenceYear: 2021, lastReferenceYear: 2021, source: "https://www.media.stellantis.com/pl-pl/citroen/press/otwarcie-zamowien-na-nowego-citroena-c3-aircross"),
        .init(brand: "Alfa Romeo", model: "MiTo", code: "955", firstReferenceYear: 2008, lastReferenceYear: 2015, source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c39-0281015573001/"),
        .init(brand: "Lancia", model: "Delta", code: "844", firstReferenceYear: 2008, lastReferenceYear: 2014, source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c39-0281015573001/"),
        .init(brand: "Peugeot", model: "207", code: "A7", firstReferenceYear: 2006, lastReferenceYear: 2010, source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c34-0281012465001/"),
        .init(brand: "Citroën", model: "C3", code: "A31", firstReferenceYear: 2005, lastReferenceYear: 2009, source: "https://www.bosch-repair-service.com/en/engine-control-unit/bosch/edc16c34-0281012621001/")
    ]

    public static func generations(brand: String, model: String) -> [ReferenceGeneration] {
        entries.filter { $0.brand == brand && $0.model == model }
            .sorted { $0.firstReferenceYear < $1.firstReferenceYear }
    }

    public static func referenceYears(brand: String, model: String, code: String) -> [Int] {
        generations(brand: brand, model: model).first { $0.code == code }?.years ?? []
    }
}
