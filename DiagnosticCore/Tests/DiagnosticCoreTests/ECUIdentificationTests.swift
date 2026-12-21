import Foundation
import XCTest
@testable import DiagnosticCore

final class ECUIdentificationTests: XCTestCase {
    private let scope = VehicleDiagnosticScope(brand: "Fixture", model: "Prototype", generation: "A", modelYear: 2020, engine: "Test")
    private let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "Prototype", requestCANID: 0x7E0, responseCANID: 0x7E8, evidence: "synthetic only")
    private let adapter = AdapterCapabilities(supportsCAN: true, supportsISO15765FlowControl: true, receivesCANIdentifiers: true, canSelectRequestHeader: true)
    private var spec: ECUIdentificationSpec {
        .init(id: "test-part", scope: scope, family: .engine, route: route,
              protocolValue: .can11Bit500, field: .partNumber, did: 0xF123, evidence: "synthetic ASCII fixture")
    }
    func testReadRegisteredFixture() async throws {
        let result = try await ECUIdentificationReader.read(spec: spec, scope: scope,
            observation: ELMProtocolObservation(reply: "6"), catalog: ECUIdentificationCatalog(entries: [spec]),
            adapter: adapter, sessionIsCurrent: { true }, now: { 0 }) { command in
                XCTAssertEqual(command, "0322F123")
                return try XCTUnwrap(ELMTransportReply(buffer: "7E8 06 62 F1 23 41 42 43>"))
            }
        XCTAssertEqual(result, .text("ABC"))
    }
    func testProductionNeverSends() async throws {
        do {
            _ = try await ECUIdentificationReader.read(spec: spec, scope: scope,
                observation: ELMProtocolObservation(reply: "6"), catalog: .production,
                adapter: adapter, sessionIsCurrent: { true }, now: { 0 }) { _ in
                    XCTFail("No production identification route")
                    throw ECUIdentificationError.invalidIdentifier
                }
            XCTFail("Unregistered spec accepted")
        } catch { XCTAssertEqual(error as? ECUIdentificationError, .unregisteredSpecification) }
    }
    func testScopeAndProtocolIsolation() throws {
        let catalog = try ECUIdentificationCatalog(entries: [spec])
        XCTAssertEqual(catalog.specifications(scope: scope, protocolValue: .can11Bit500).count, 1)
        XCTAssertTrue(catalog.specifications(scope: scope, protocolValue: .can29Bit500).isEmpty)
        let other = VehicleDiagnosticScope(brand: "Fixture", model: "Prototype", generation: "A", modelYear: 2021, engine: "Test")
        XCTAssertTrue(catalog.specifications(scope: other, protocolValue: .can11Bit500).isEmpty)
        XCTAssertThrowsError(try ECUIdentificationCatalog(entries: [spec, spec]))
    }
    func testCorrelationNeverInfersIdentity() throws {
        let report = try StandardECUDiscovery.parseCAN("7E8 06 41 00 80 00 00 00",
            observation: ELMProtocolObservation(reply: "6"))
        XCTAssertEqual(ECUDiscoveryReporting.correlate(report: report, scope: scope, catalog: .production).first?.referenceIDs, [])
        XCTAssertEqual(ECUDiscoveryReporting.correlate(report: report, scope: scope,
            catalog: try ECUIdentificationCatalog(entries: [spec])).first?.referenceIDs, ["test-part"])
        let text = ECUDiscoveryReporting.text(report: report, scope: scope, catalog: .production)
        XCTAssertTrue(text.contains("7E8"))
        XCTAssertTrue(text.contains("не подтверждены"))
    }
}
