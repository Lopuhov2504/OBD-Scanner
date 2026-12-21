import XCTest
@testable import DiagnosticCore

final class ECURouteEvidenceIndexTests: XCTestCase {
    func testExactVariantAndEmptyProduction() throws {
        let scope = VehicleDiagnosticScope(brand: "Fiat", model: "Fixture", generation: "A", modelYear: 2020, engine: "Fixture")
        let route = VerifiedECURoute(id: "fixture", brand: "Fiat", model: "Fixture", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let row = ECURouteEvidenceRecord(id: "fixture", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, market: "Test", transmission: "Test", network: "Test", source: "synthetic")
        let index = try ECURouteEvidenceIndex(records: [row])
        XCTAssertEqual(index.references(scope: scope, market: "Test", transmission: "Test", network: "Test", protocolValue: .can11Bit500), [row])
        XCTAssertTrue(index.references(scope: scope, market: "Other", transmission: "Test", network: "Test", protocolValue: .can11Bit500).isEmpty)
        XCTAssertThrowsError(try ECURouteEvidenceIndex(records: [row, row]))
        XCTAssertEqual(ECURouteEvidenceIndex.production.coverage.count, 9)
        XCTAssertTrue(ECURouteEvidenceIndex.production.coverage.values.allSatisfy { $0 == 0 })
    }
}
