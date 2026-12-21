import Foundation
import XCTest
@testable import DiagnosticCore

final class VINCatalogLookupTests: XCTestCase {
    private func data(_ make: String, _ model: String, _ year: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["Results": [["Make": make, "Model": model, "ModelYear": year]]])
    }

    func testVINValidation() throws {
        XCTAssertEqual(try VINCatalogLookup.normalizedVIN(" 1c4rjfag0ec123456 "), "1C4RJFAG0EC123456")
        for value in ["123", "1C4RJFAG0EC12345I", "1C4RJFAG0EC12345O", "1C4RJFAG0EC12345Q"] {
            XCTAssertThrowsError(try VINCatalogLookup.normalizedVIN(value))
        }
    }

    func testCatalogSuggestion() throws {
        let match = try VINCatalogLookup.decode(data("JEEP", "Grand Cherokee", "2014"))
        XCTAssertEqual(match.brand, "Jeep")
        XCTAssertEqual(match.model, "Grand Cherokee")
        XCTAssertEqual(match.modelYear, 2014)
    }

    func testBrandAliases() throws {
        XCTAssertEqual(try VINCatalogLookup.decode(data("RAM", "1500", "2020")).model, "RAM 1500")
        XCTAssertEqual(try VINCatalogLookup.decode(data("CITROEN", "C4", "2017")).brand, "Citroën")
        XCTAssertEqual(try VINCatalogLookup.decode(data("FIAT", "500", "2015")).brand, "Fiat / Fiat Professional")
    }

    func testUnknownAndIncompleteAreNotGuessed() {
        for row in [("JEEP", "Unknown", "2014"), ("FORD", "Focus", "2020"),
                    ("JEEP", "Grand Cherokee", ""), ("JEEP", "", "2014")] {
            XCTAssertThrowsError(try VINCatalogLookup.decode(data(row.0, row.1, row.2)))
        }
    }
}
