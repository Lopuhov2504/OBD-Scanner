import XCTest
@testable import DiagnosticCore

final class ECUIdentitySnapshotTests: XCTestCase {
    func testSoftwareDoesNotImplyPartNumber() throws {
        let scope = VehicleDiagnosticScope(brand: "Fixture", model: "Test", generation: "A", modelYear: 2020, engine: "Test")
        let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "Test", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let spec = ECUIdentificationSpec(id: "sw", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, field: .softwareVersion, did: 0xF123, evidence: "synthetic")
        var snapshot = ECUIdentitySnapshot(scope: scope, route: route, protocolValue: .can11Bit500)
        XCTAssertNil(snapshot.softwareVersion)
        let catalog = try ECUIdentificationCatalog(entries: [spec])
        try snapshot.record(spec: spec, value: .text("01.02"), catalog: catalog)
        XCTAssertEqual(snapshot.softwareVersion, .text("01.02"))
        XCTAssertNil(snapshot.partNumber)
        try snapshot.record(spec: spec, value: .negative(0x31), catalog: catalog)
        XCTAssertEqual(snapshot.softwareVersion, .negative(0x31))
        XCTAssertThrowsError(try snapshot.record(spec: spec, value: .text("fake"), catalog: .production))
    }
}
