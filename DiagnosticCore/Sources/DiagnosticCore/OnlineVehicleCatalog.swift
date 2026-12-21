import Foundation

/// A listing from the public US vPIC dataset, not a local compatibility record.
public struct OnlineModelReference: Equatable, Hashable, Identifiable {
    public let make: String
    public let model: String
    public let modelYear: Int
    public var id: String { "\(make)|\(model)|\(modelYear)" }
}

public enum OnlineVehicleCatalog {
    private static let makes: [String: [String]] = [
        "Alfa Romeo": ["Alfa Romeo"], "Fiat / Fiat Professional": ["Fiat", "Fiat Professional"],
        "Lancia": ["Lancia"], "Abarth": ["Abarth"], "Dodge / RAM": ["Dodge", "RAM"],
        "Chrysler": ["Chrysler"], "Jeep": ["Jeep"], "Peugeot": ["Peugeot"], "Citroën": ["Citroen"]
    ]

    public static func makes(for brand: String) -> [String] { makes[brand] ?? [] }

    public static func url(make: String, year: Int) -> URL? {
        guard (1996...2100).contains(year), makes.values.flatMap({ $0 }).contains(make),
              let encoded = make.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
        else { return nil }
        return URL(string: "https://vpic.nhtsa.dot.gov/api/vehicles/GetModelsForMakeYear/make/\(encoded)/modelyear/\(year)?format=json")
    }

    private struct Reply: Decodable { let Results: [Row] }
    private struct Row: Decodable { let Make_Name: String?; let Model_Name: String? }
    private static func key(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func decode(_ data: Data, make: String, year: Int) throws -> [OnlineModelReference] {
        guard url(make: make, year: year) != nil else { throw VINLookupError.incompleteResponse }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        var seen = Set<String>()
        return reply.Results.compactMap { row -> OnlineModelReference? in
            guard let reportedMake = row.Make_Name, key(reportedMake) == key(make),
                  let raw = row.Model_Name else { return nil }
            let model = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !model.isEmpty else { return nil }
            let display = key(make) == "ram" && !key(model).hasPrefix("ram ") ? "RAM " + model : model
            guard seen.insert(key(display)).inserted else { return nil }
            return .init(make: make, model: display, modelYear: year)
        }.sorted { $0.model.localizedStandardCompare($1.model) == .orderedAscending }
    }
}
