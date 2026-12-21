import XCTest
@testable import DiagnosticCore

final class ReferenceVehicleIndexTests: XCTestCase {
    func testAllNineGroupsAndUniqueIDs() throws {
        let catalog = try CoverageCatalog(entries: ReferenceVehicleIndex.entries)
        XCTAssertEqual(ReferenceVehicleIndex.brands.count, 9)
        XCTAssertEqual(Set(catalog.brands), Set(ReferenceVehicleIndex.brands))
        for brand in ReferenceVehicleIndex.brands {
            XCTAssertFalse(ReferenceVehicleIndex.models(for: brand).isEmpty)
        }
        XCTAssertEqual(catalog.verified.count, 0)
    }

    func testSearchIsScopedToBrand() {
        XCTAssertEqual(ReferenceVehicleIndex.models(for: "Jeep", matching: "grand cherokee").map(\.model), ["Grand Cherokee"])
        XCTAssertTrue(ReferenceVehicleIndex.models(for: "Abarth", matching: "Grand Cherokee").isEmpty)
        XCTAssertTrue(ReferenceVehicleIndex.models(for: "Unknown").isEmpty)
    }

    func testReferenceNamesDoNotImplyVehicleSupport() {
        XCTAssertTrue(ReferenceVehicleIndex.entries.allSatisfy {
            $0.status == .referenceListed && $0.ecu == nil && $0.capability == nil
                && $0.modelYear == nil && $0.generation == nil
        })
    }
}
