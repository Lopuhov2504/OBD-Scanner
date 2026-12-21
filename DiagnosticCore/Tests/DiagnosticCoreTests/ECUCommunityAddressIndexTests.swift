import XCTest
@testable import DiagnosticCore

final class ECUCommunityAddressIndexTests: XCTestCase {
    func testCommunityReferencesAreSeparateFromExecutableRoutes() throws {
        let peugeot = ECUCommunityAddressIndex.references(brand: "Peugeot")
        XCTAssertEqual(peugeot.count, 8)
        XCTAssertEqual(peugeot, ECUCommunityAddressIndex.references(brand: "Citroën"))
        XCTAssertEqual(Set(peugeot.map(\.id)).count, 8)
        XCTAssertTrue(peugeot.allSatisfy { $0.requestID <= 0x7FF && $0.responseID <= 0x7FF && $0.requestID != $0.responseID })
        XCTAssertEqual(peugeot.first(where: { $0.family == .body })?.addressSummary, "TX 752 / RX 652")
        for brand in ReferenceVehicleIndex.brands where brand != "Peugeot" && brand != "Citroën" {
            XCTAssertTrue(ECUCommunityAddressIndex.references(brand: brand).isEmpty)
        }
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
    }
}
