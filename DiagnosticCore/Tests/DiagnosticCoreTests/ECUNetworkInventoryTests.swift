import XCTest
@testable import DiagnosticCore

final class ECUNetworkInventoryTests: XCTestCase {
    func testReferenceDoesNotCrossMarket() throws {
        let scope = VehicleDiagnosticScope(brand: "Fixture", model: "Test", generation: "A", modelYear: 2020, engine: "Test")
        let ref = ECUNetworkReference(id: "fixture", scope: scope, market: "A", transmission: "T",
            name: "Synthetic gateway", access: .restricted, source: "fixture")
        let index = try ECUNetworkInventory(entries: [ref])
        XCTAssertEqual(index.references(scope: scope, market: "A", transmission: "T"), [ref])
        XCTAssertTrue(index.references(scope: scope, market: "B", transmission: "T").isEmpty)
        XCTAssertTrue(ECUNetworkInventory.production.entries.isEmpty)
        XCTAssertThrowsError(try ECUNetworkInventory(entries: [ref, ref]))
    }
}
