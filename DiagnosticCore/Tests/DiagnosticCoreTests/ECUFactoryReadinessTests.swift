import XCTest
@testable import DiagnosticCore

final class ECUFactoryReadinessTests: XCTestCase {
    func testProductionCoverageAndReadiness() {
        let rows = ECUFactoryCoverage.current
        XCTAssertEqual(rows.map(\.brand), ReferenceVehicleIndex.brands)
        XCTAssertEqual(rows.reduce(0) { $0 + $1.componentReferences }, DocumentedECUIndex.entries.count)
        XCTAssertTrue(rows.allSatisfy { $0.routeReferences == 0 && $0.identificationSpecifications == 0 })
        let scope = VehicleDiagnosticScope(brand: "Alfa Romeo", model: "Giulia", generation: "952", modelYear: 2019, engine: "2.0")
        XCTAssertEqual(ECUFactoryReadiness.assess(scope: scope, market: "US", transmission: "AT", network: "CAN", protocolValue: .can11Bit500), .noDocumentedRoute)
    }

    func testExactVariantAndMatchingSpecificationStillRequireHardware() throws {
        let scope = VehicleDiagnosticScope(brand: "Fixture", model: "Test", generation: "A", modelYear: 2020, engine: "Test")
        let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "Test", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let record = ECURouteEvidenceRecord(id: "fixture", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, market: "A", transmission: "T", network: "N", source: "synthetic")
        let routes = try ECURouteEvidenceIndex(records: [record])
        let spec = ECUIdentificationSpec(id: "fixture-part", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, field: .partNumber, did: 0xF123, evidence: "synthetic")
        let specs = try ECUIdentificationCatalog(entries: [spec])
        XCTAssertEqual(ECUFactoryReadiness.assess(scope: scope, market: "B", transmission: "T", network: "N", protocolValue: .can11Bit500, routes: routes, specifications: specs), .noDocumentedRoute)
        XCTAssertEqual(ECUFactoryReadiness.assess(scope: scope, market: "A", transmission: "T", network: "N", protocolValue: .can11Bit500, routes: routes), .noIdentificationSpecification)
        XCTAssertEqual(ECUFactoryReadiness.assess(scope: scope, market: "A", transmission: "T", network: "N", protocolValue: .can11Bit500, routes: routes, specifications: specs), .hardwareValidationRequired)
    }
}
