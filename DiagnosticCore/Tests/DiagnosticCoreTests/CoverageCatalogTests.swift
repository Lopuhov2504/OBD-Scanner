import XCTest
@testable import DiagnosticCore

final class CoverageCatalogTests: XCTestCase {
    func testBrandFilterAndVerifiedSupport() throws {
        let catalog = try CoverageCatalog(entries: [
            VehicleCoverage(id: "one", brand: "Brand One", model: "Model A", status: .referenceListed),
            VehicleCoverage(id: "two", brand: "Brand Two", model: "Model B", status: .vehicleTested)
        ])
        XCTAssertEqual(catalog.brands, ["Brand One", "Brand Two"])
        XCTAssertEqual(catalog.vehicles(for: "brand one").count, 1)
        XCTAssertEqual(catalog.verified.map(\.id), ["two"])
    }

    func testDuplicateIdsRejected() {
        let entry = VehicleCoverage(id: "same", brand: "Brand", model: "Model")
        XCTAssertThrowsError(try CoverageCatalog(entries: [entry, entry]))
    }

    func testMissingBrandRejected() {
        XCTAssertThrowsError(try CoverageCatalog(entries: [
            VehicleCoverage(id: "one", brand: " ", model: "Model")
        ]))
    }

    func testImpossibleYearRejected() {
        XCTAssertThrowsError(try CoverageCatalog(entries: [
            VehicleCoverage(id: "one", brand: "Brand", model: "Model", modelYear: 1600)
        ]))
    }
}
