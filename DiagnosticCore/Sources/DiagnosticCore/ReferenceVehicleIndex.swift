import Foundation

/// Independently authored initial model-name index, not a compatibility list.
/// No generation, engine, ECU or protocol mapping is inferred from these names.
public enum ReferenceVehicleIndex {
    private static let groups: [(String, String, [String])] = [
        ("alfa", "Alfa Romeo", ["147", "156", "159", "166", "Giulietta", "Giulia", "MiTo", "Stelvio", "Tonale", "Junior", "Brera", "Spider", "GT", "4C"]),
        ("fiat", "Fiat / Fiat Professional", ["500", "500L", "500X", "Panda", "Grande Punto", "Punto", "Tipo", "Bravo", "Stilo", "Croma", "Doblo", "Fiorino", "Ducato", "Scudo", "Talento", "Freemont", "Fullback", "Qubo", "Grande Panda"]),
        ("lancia", "Lancia", ["Ypsilon", "Delta", "Musa", "Phedra", "Thesis", "Lybra", "Thema", "Voyager", "Flavia"]),
        ("abarth", "Abarth", ["500", "595", "695", "Grande Punto", "Punto Evo", "124 Spider", "500e", "600e"]),
        ("dodge", "Dodge / RAM", ["Charger", "Challenger", "Durango", "Journey", "Caliber", "Avenger", "Grand Caravan", "Nitro", "Hornet", "Dart", "RAM 1500", "RAM 2500", "RAM 3500", "RAM ProMaster", "RAM ProMaster City"]),
        ("chrysler", "Chrysler", ["300", "300C", "200", "Sebring", "PT Cruiser", "Pacifica", "Voyager", "Town & Country", "Crossfire", "Aspen"]),
        ("jeep", "Jeep", ["Grand Cherokee", "Cherokee", "Wrangler", "Gladiator", "Compass", "Patriot", "Renegade", "Commander", "Avenger", "Wagoneer", "Grand Wagoneer"]),
        ("peugeot", "Peugeot", ["206", "207", "208", "307", "308", "408", "407", "508", "2008", "3008", "5008", "Partner", "Rifter", "Expert", "Traveller", "Boxer", "108", "107", "RCZ"]),
        ("citroen", "Citroën", ["C1", "C2", "C3", "C3 Aircross", "C4", "C4 Cactus", "C4 Picasso", "Grand C4 Picasso", "C4 SpaceTourer", "C5", "C5 Aircross", "C5 X", "C6", "C8", "Berlingo", "Jumpy", "SpaceTourer", "Jumper", "DS3", "DS4", "DS5"])
    ]

    public static var brands: [String] { groups.map { $0.1 } }

    public static let entries: [VehicleCoverage] = groups.flatMap { group in
        group.2.enumerated().map { index, model in
            VehicleCoverage(id: "\(group.0)-\(index + 1)", brand: group.1,
                            model: model, status: .referenceListed)
        }
    }

    public static func models(for brand: String, matching query: String = "") -> [VehicleCoverage] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.filter {
            $0.brand == brand && (q.isEmpty || $0.model.localizedCaseInsensitiveContains(q))
        }.sorted { $0.model.localizedStandardCompare($1.model) == .orderedAscending }
    }
}
