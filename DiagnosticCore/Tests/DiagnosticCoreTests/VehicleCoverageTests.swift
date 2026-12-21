import XCTest
@testable import DiagnosticCore

final class VehicleCoverageTests: XCTestCase {
    func testCoverageWorksAcrossDifferentBrands() {
        let entries = [
            VehicleCoverage(id: "a", brand: "Brand A", model: "Model A", status: .referenceListed),
            VehicleCoverage(id: "b", brand: "Brand B", model: "Model B", status: .vehicleTested)
        ]
        XCTAssertEqual(CoverageReport.testedCount(entries), 1)
        XCTAssertEqual(CoverageReport.summary(entries)[.referenceListed], 1)
        XCTAssertEqual(CoverageReport.summary(entries)[.vehicleTested], 1)
    }

    func testJSONRoundTripPreservesVariantAndStatus() throws {
        let original = VehicleCoverage(id: "test", brand: "Brand", model: "Model",
            generation: "G2", modelYear: 2020, variant: "2.0", ecu: "PCM",
            capability: "Read DTC", status: .simulatorTested)
        let encoded = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(VehicleCoverage.self, from: encoded), original)
    }
}
