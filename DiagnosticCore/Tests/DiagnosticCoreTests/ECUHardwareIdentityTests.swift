import XCTest
@testable import DiagnosticCore

final class ECUHardwareIdentityTests: XCTestCase {
    func testHardwareAndSoftwareRemainIndependent() throws {
        let scope = VehicleDiagnosticScope(brand: "Fixture", model: "Test", generation: "A", modelYear: 2020, engine: "Test")
        let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "Test", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let hw = ECUIdentificationSpec(id: "hw", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, field: .hardwareVersion, did: 0xF124, evidence: "synthetic", encoding: .hexadecimal)
        let sw = ECUIdentificationSpec(id: "sw", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, field: .softwareVersion, did: 0xF125, evidence: "synthetic")
        let catalog = try ECUIdentificationCatalog(entries: [hw, sw])
        var snapshot = ECUIdentitySnapshot(scope: scope, route: route, protocolValue: .can11Bit500)
        try snapshot.record(spec: hw, value: .text(try hw.encoding.decode([0,2])), catalog: catalog)
        try snapshot.record(spec: sw, value: .timedOut, catalog: catalog)
        XCTAssertEqual(snapshot.hardwareVersion, .text("0002"))
        XCTAssertEqual(snapshot.softwareVersion, .timedOut)
        XCTAssertNil(snapshot.manufacturer)
        XCTAssertNil(snapshot.model)
        XCTAssertNil(snapshot.partNumber)
    }
}
