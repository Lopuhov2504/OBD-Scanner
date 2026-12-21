import Foundation

public enum VINLookupError: Error, Equatable {
    case invalidVIN
    case incompleteResponse
    case unsupportedMake
    case unlistedModel
}

public struct VINVehicleSuggestion: Equatable {
    public let brand: String
    public let model: String
    public let modelYear: Int
    public let reportedMake: String
}

/// Maps only exact, unambiguous catalog matches. No generation, engine,
/// transmission or ECU is inferred from VIN or from a model-year match.
public enum VINCatalogLookup {
    public static func normalizedVIN(_ raw: String) throws -> String {
        let vin = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let allowed = Set("0123456789ABCDEFGHJKLMNPRSTUVWXYZ".utf8)
        guard vin.utf8.count == 17, vin.utf8.allSatisfy({ allowed.contains($0) }) else {
            throw VINLookupError.invalidVIN
        }
        return vin
    }

    private struct Reply: Decodable {
        let Results: [Row]
    }

    private struct Row: Decodable {
        let ErrorCode: String?
        let VIN: String?
        let Make: String?
        let Model: String?
        let ModelYear: String?
    }

    private static func key(_ value: String) -> String {
        value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func decode(_ data: Data, requestedVIN: String? = nil) throws -> VINVehicleSuggestion {
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard reply.Results.count == 1, let row = reply.Results.first,
              let make = row.Make, let model = row.Model,
              let yearText = row.ModelYear, let year = Int(yearText),
              (1886...2100).contains(year), !key(make).isEmpty, !key(model).isEmpty else {
            throw VINLookupError.incompleteResponse
        }
        if let requestedVIN {
            let expected = try normalizedVIN(requestedVIN)
            guard let reported = row.VIN, try normalizedVIN(reported) == expected,
                  row.ErrorCode?.trimmingCharacters(in: .whitespacesAndNewlines) == "0" else {
                throw VINLookupError.incompleteResponse
            }
        }
        let aliases: [String: String] = [
            "alfa romeo": "Alfa Romeo", "fiat": "Fiat / Fiat Professional",
            "fiat professional": "Fiat / Fiat Professional", "lancia": "Lancia",
            "abarth": "Abarth", "dodge": "Dodge / RAM", "ram": "Dodge / RAM",
            "chrysler": "Chrysler", "jeep": "Jeep", "peugeot": "Peugeot", "citroen": "Citroën"
        ]
        guard let brand = aliases[key(make)] else { throw VINLookupError.unsupportedMake }
        let candidates = ReferenceVehicleIndex.models(for: brand).filter { entry in
            let modelKey = key(model)
            let entryKey = key(entry.model)
            return entryKey == modelKey ||
                (key(make) == "ram" && entryKey == "ram " + modelKey)
        }
        guard candidates.count == 1, let entry = candidates.first else { throw VINLookupError.unlistedModel }
        return VINVehicleSuggestion(brand: brand, model: entry.model, modelYear: year, reportedMake: make)
    }
}
