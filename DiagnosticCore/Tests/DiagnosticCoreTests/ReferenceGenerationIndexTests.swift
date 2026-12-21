import XCTest
@testable import DiagnosticCore

final class ReferenceGenerationIndexTests: XCTestCase {
    func testIntegrity() {
        let entries = ReferenceGenerationIndex.entries
        XCTAssertEqual(Set(entries.map(\.brand)), Set(ReferenceVehicleIndex.brands))
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        for entry in entries {
            XCTAssertTrue(ReferenceVehicleIndex.models(for: entry.brand).contains { $0.model == entry.model })
            XCTAssertFalse(entry.years.isEmpty)
            XCTAssertTrue(entry.source.hasPrefix("https://"))
        }
    }

    func testScopedSelection() {
        XCTAssertTrue(ReferenceGenerationIndex.referenceYears(brand: "Jeep", model: "Grand Cherokee", code: "WK2").contains(2014))
        XCTAssertTrue(ReferenceGenerationIndex.referenceYears(brand: "Jeep", model: "Wrangler", code: "WK2").isEmpty)
        XCTAssertTrue(ReferenceGenerationIndex.generations(brand: "Unknown", model: "500").isEmpty)
        XCTAssertEqual(ReferenceGenerationIndex.generations(brand: "Peugeot", model: "308").map(\.code), ["T7", "T9"])
    }
}
