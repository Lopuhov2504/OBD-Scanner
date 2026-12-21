import XCTest
@testable import DiagnosticCore

final class VehicleECUIndexTests: XCTestCase {
    private let scope = VehicleDiagnosticScope(brand: "Fixture", model: "A", generation: "G", modelYear: 2020, engine: "E")
    private func record(id: String = "fixture", code: String = "6", evidence: String = "synthetic test") -> VehicleECUAssociation {
        .init(id: id, scope: scope, family: .engine, ecuName: "Fixture ECU", protocolCode: code, evidence: evidence)
    }

    func testExactScopeAndFamily() throws {
        let index = try VehicleECUIndex(entries: [record()])
        XCTAssertEqual(index.associations(for: scope, family: .engine).count, 1)
        XCTAssertTrue(index.associations(for: scope, family: .abs).isEmpty)
        let otherYear = VehicleDiagnosticScope(brand: "Fixture", model: "A", generation: "G", modelYear: 2021, engine: "E")
        XCTAssertTrue(index.associations(for: otherYear, family: .engine).isEmpty)
        let otherEngine = VehicleDiagnosticScope(brand: "Fixture", model: "A", generation: "G", modelYear: 2020, engine: "F")
        XCTAssertTrue(index.associations(for: otherEngine, family: .engine).isEmpty)
    }

    func testInvalidRecordsRejected() {
        for entry in [record(code: "0"), record(code: "invalid"), record(evidence: "")] {
            XCTAssertThrowsError(try VehicleECUIndex(entries: [entry]))
        }
        XCTAssertThrowsError(try VehicleECUIndex(entries: [record(), record()]))
    }

    func testProductionDoesNotInventRoutes() {
        XCTAssertTrue(VehicleECUIndex.production.entries.isEmpty)
        XCTAssertTrue(VehicleECUIndex.production.associations(for: scope, family: .engine).isEmpty)
    }
}
