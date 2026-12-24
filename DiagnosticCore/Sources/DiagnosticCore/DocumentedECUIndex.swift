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
        .init(id: "br-208-2024", brand: "Peugeot", model: "208", years: 2024...2024, family: .engine, name: "ECM", condition: "Бразилия, MY2024, только автомобили из кампании 23.05.2025.", source: "https://www.media.stellantis.com/br-pt/corporate/press/comunicado-de-recall-modelos-marca-peugeot"),
        .init(id: "tcm-WK-2014", brand: "Jeep", model: "Grand Cherokee", years: 2014...2014, family: .transmission, name: "TCM", condition: "WK, 845RE · DFL, двигатели 3.6 ERB или 3.0 EHD. Сверьте коды комплектации.", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148601-9999.pdf"),
        .init(id: "tcm-LX-2014", brand: "Chrysler", model: "300", years: 2014...2014, family: .transmission, name: "TCM", condition: "LX, 845RE · DFL, двигатели 3.6 ERB или 3.0 EHD. Сверьте коды комплектации.", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148601-9999.pdf"),
        .init(id: "tcm-LD-2014", brand: "Dodge / RAM", model: "Charger", years: 2014...2014, family: .transmission, name: "TCM", condition: "LD, 845RE · DFL, двигатели 3.6 ERB. Сверьте коды комплектации.", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148601-9999.pdf"),
        .init(id: "tcm-WD-2014", brand: "Dodge / RAM", model: "Durango", years: 2014...2014, family: .transmission, name: "TCM", condition: "WD, 845RE · DFL, двигатели 3.6 ERB. Сверьте коды комплектации.", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148601-9999.pdf"),
        .init(id: "tcm-DS-2014", brand: "Dodge / RAM", model: "RAM 1500", years: 2014...2014, family: .transmission, name: "TCM", condition: "DS, 845RE · DFL, двигатели 3.6 ERB. Сверьте коды комплектации.", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10148601-9999.pdf"),
        .init(id: "tcm-KL-2015", brand: "Jeep", model: "Cherokee", years: 2015...2015, family: .transmission, name: "TCM", condition: "KL, 948TE · DFH / DFJ, двигатели 2.4 ED6 или 3.2 EHB. Выпуск по 21.10.2014 включительно. Сверьте коды комплектации.", source: "https://static.nhtsa.gov/odi/tsbs/2014/MC-10218194-9999.pdf"),
        .init(id: "tcm-UF-2015", brand: "Chrysler", model: "200", years: 2015...2015, family: .transmission, name: "TCM", condition: "UF, 948TE · DFH, двигатели 2.4 ED6. Выпуск по 25.10.2014 включительно. Сверьте коды комплектации.", source: "https://static.nhtsa.gov/odi/tsbs/2014/MC-10218194-9999.pdf"),
        .init(id: "wk-18-041-13", brand: "Jeep", model: "Grand Cherokee", years: 2014...2014, family: .engine, name: "PCM", condition: "Бюллетень 18-041-13, WK. Двигатели ERB 3.6, EZH 5.7 или EHD 3.0. Выпуск по 26.08.2013 включительно. Упоминается P0606.", source: "https://static.nhtsa.gov/odi/tsbs/2013/SB-10063340-0335.pdf"),
        .init(id: "c3-br-2025", brand: "Citroën", model: "C3", years: 2025...2025, family: .engine, name: "ECM", condition: "Бразилия, MY2025. Только автомобили из кампании с 26.05.2025.", source: "https://www.media.stellantis.com/br-pt/corporate/press/comunicado-de-recall-modelos-marca-citroen"),
        .init(id: "ypsilon-2024-be", brand: "Lancia", model: "Ypsilon", years: 2024...2024, family: .abs, name: "ESC · система стабилизации", condition: "Бельгия, каталог 05.2024, Y2L. Указана система ESC, тип и номер блока не указаны.", source: "https://nocache.media.stellantis.com/uploads/be/attachment/202405_lancia_y_my24-665582ce3a081.pdf#page=4"),
        .init(id: "grand-caravan-2014-pcm", brand: "Dodge / RAM", model: "Grand Caravan", years: 2014...2014, family: .engine, name: "PCM", condition: "Бюллетень 18-069-15 · 3.6 ERB", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10216145-9999.pdf#page=1"),
        .init(id: "journey-2014-pcm", brand: "Dodge / RAM", model: "Journey", years: 2014...2014, family: .engine, name: "PCM", condition: "Бюллетень 18-069-15 · 3.6 ERB · выпуск по 11.09.2013 включительно", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10216145-9999.pdf#page=1"),
        .init(id: "town-country-2014-pcm", brand: "Chrysler", model: "Town & Country", years: 2014...2014, family: .engine, name: "PCM", condition: "Бюллетень 18-069-15 · 3.6 ERB", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10216145-9999.pdf#page=1"),
        .init(id: "compass-2016-pcm", brand: "Jeep", model: "Compass", years: 2016...2016, family: .engine, name: "PCM", condition: "Бюллетень 18-048-16 · NAFTA, APAC и EMEA · ED3, ECN или ECT · выпуск по 22.03.2016 включительно", source: "https://static.nhtsa.gov/odi/tsbs/2016/MC-10224668-9999.pdf#page=1"),
        .init(id: "patriot-2016-pcm", brand: "Jeep", model: "Patriot", years: 2016...2016, family: .engine, name: "PCM", condition: "Бюллетень 18-048-16 · NAFTA, APAC и EMEA · ED3, ECN или ECT · выпуск по 22.03.2016 включительно", source: "https://static.nhtsa.gov/odi/tsbs/2016/MC-10224668-9999.pdf#page=1"),
        .init(id: "junior-2024-component", brand: "Alfa Romeo", model: "Junior", years: 2024...2024, family: .abs, name: "ABS / ESC · системы", condition: "Италия, каталог 02.05.2024. Указаны ABS и ESC, номер блока и маршрут не установлены; год — год справочника.", source: "https://www.media.stellantis.com/uploads/it/model-pricelist/alfaromeojuniorlistinodel2maggio2024-663509eabe833.pdf#page=4"),
        .init(id: "grande-panda-2025-component", brand: "Fiat / Fiat Professional", model: "Grande Panda", years: 2025...2025, family: .abs, name: "ESP / ABS · системы", condition: "Польша, прайс-лист 28.01.2025; только указанные Hybrid и E, опции Y2L/Y08. Тип блока и адрес не установлены; год — год справочника.", source: "https://www.media.stellantis.com/uploads/pl/model-pricelist/grandepandacennik-6798da5b6eef2.pdf#page=3"),
        .init(id: "thema-2011-component", brand: "Lancia", model: "Thema", years: 2011...2011, family: .abs, name: "ESC · система стабилизации", condition: "Нидерланды, презентация серии 2011; указана штатная ESC. Тип блока и адрес не установлены; год — год справочника.", source: "https://www.media.stellantis.com/nl-nl/lancia/press/lancia-op-de-autorai-2011"),
        .init(id: "abarth695-2022-component", brand: "Abarth", model: "695", years: 2022...2022, family: .abs, name: "ESC · система стабилизации", condition: "Польша, MY22, 695/695C, опция 392; не указан конкретный контроллер.", source: "https://www.media.stellantis.com/uploads/pl/model-pricelist/abarth595cennik-63861f532ac5d.pdf#page=8"),
        .init(id: "challenger-2014-component", brand: "Dodge / RAM", model: "Challenger", years: 2014...2014, family: .engine, name: "PCM", condition: "Бюллетень 18-086-15 Rev. A, LC, MY2014, двигатель ERB 3.6; требуется сверка применимости. Источник не устанавливает маршрут.", source: "https://static.nhtsa.gov/odi/tsbs/2015/MC-10159949-9999.pdf#page=1"),
        .init(id: "voyager-2021-component", brand: "Chrysler", model: "Voyager", years: 2021...2021, family: .body, name: "BCM", condition: "Кампания Y12, MY2021 RU, LMG и HAK, только включённые автомобили. Упомянута связь BCM с HVAC; адрес не указан.", source: "https://static.nhtsa.gov/odi/tsbs/2021/MC-10190680-9999.pdf#page=1"),
        .init(id: "gladiator-2020-component", brand: "Jeep", model: "Gladiator", years: 2020...2020, family: .abs, name: "ESC · система стабилизации", condition: "Презентация MY2020; ESC с функцией снижения риска опрокидывания указана в перечне доступного оснащения; сверить комплектацию.", source: "https://www.media.stellantis.com/em-en/jeep/press/all-new-2020-jeep-gladiator-the-most-capable-jeep-truck-ever"),
        .init(id: "peugeot408-2023-component", brand: "Peugeot", model: "408", years: 2023...2023, family: .abs, name: "ESP · система стабилизации", condition: "Великобритания, каталог 04.2023, Allure/Allure Premium/GT. Указана ESP; тип блока не назван, год — год справочника.", source: "https://www.media.stellantis.com/uploads/uk/model-pricelist/peugeot408pricespecapr23-6455a509ae957.pdf#page=19"),
        .init(id: "c5x-2022-component", brand: "Citroën", model: "C5 X", years: 2022...2022, family: .abs, name: "ESP · система стабилизации", condition: "Великобритания, каталог 08.2022; система ESP указана для перечисленных комплектаций. Тип блока неизвестен; год — год справочника.", source: "https://www.media.stellantis.com/uploads/uk/model-pricelist/citroencarpricelistaug22-63049d5352060.pdf#page=36")
    ]

    public static func references(brand: String, model: String, year: Int?, family: VehicleECUFamily) -> [DocumentedECUReference] {
        guard let year else { return [] }
        return entries.filter { $0.brand == brand && $0.model == model && $0.years.contains(year) && $0.family == family }
    }
}
