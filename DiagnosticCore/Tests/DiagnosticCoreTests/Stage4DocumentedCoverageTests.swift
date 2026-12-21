import XCTest
@testable import DiagnosticCore

final class Stage4DocumentedCoverageTests: XCTestCase {
    func testDocumentedReferencesAreNotRoutes() {
        let records = DocumentedECUIndex.entries
        XCTAssertEqual(Set(records.map(\.id)).count, records.count)
        XCTAssertTrue(records.allSatisfy { ReferenceVehicleIndex.brands.contains($0.brand) && $0.source.hasPrefix("https://") && !$0.condition.isEmpty })
        XCTAssertFalse(DocumentedECUIndex.references(brand: "Fiat / Fiat Professional", model: "500", year: 2013, family: .engine).isEmpty)
        XCTAssertTrue(DocumentedECUIndex.references(brand: "Fiat / Fiat Professional", model: "500", year: 2020, family: .engine).isEmpty)
        XCTAssertEqual(Set(ECURouteEvidenceIndex.production.coverage.keys), Set(ReferenceVehicleIndex.brands))
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
    }
}
