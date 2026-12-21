import Foundation
import XCTest
@testable import DiagnosticCore

final class ECUIdentificationBatchTests: XCTestCase {
    func testFiveFieldsOnInjectedTransport() async throws {
        let scope = VehicleDiagnosticScope(brand: "Fixture", model: "Prototype", generation: "A", modelYear: 2020, engine: "Test")
        let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "Prototype", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let record = ECURouteEvidenceRecord(id: "fixture", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, market: "A", transmission: "T", network: "N", source: "synthetic")
        let network = ECUNetworkReference(id: "N", scope: scope, market: "A", transmission: "T",
            name: "Fixture", access: .standardOBD, source: "synthetic")
        let routes = try ECURouteEvidenceIndex(records: [record])
        let networks = try ECUNetworkInventory(entries: [network])
        let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        let specs = ECUIdentificationSpec.Field.allCases.enumerated().map { index, field in
            ECUIdentificationSpec(id: "spec-\(index)", scope: scope, family: .engine, route: route,
                protocolValue: .can11Bit500, field: field, did: UInt16(0xF120 + index), evidence: "synthetic")
        }
        let catalog = try ECUIdentificationCatalog(entries: specs)
        let plan = try ECUIdentificationPlan(recordID: "fixture", scope: scope, market: "A", transmission: "T",
            networkID: "N", session: session, routes: routes, networks: networks, catalog: catalog)
        let adapter = AdapterCapabilities(supportsCAN: true, supportsISO15765FlowControl: true,
            receivesCANIdentifiers: true, canSelectRequestHeader: true)
        var commands: [String] = []
        let result = try await ECUIdentificationBatch.run(plan: plan, session: session, catalog: catalog,
            adapter: adapter, sessionIsCurrent: { true }, now: { 0 }) { command in
            commands.append(command)
            let didLow = String(command.suffix(2))
            return try XCTUnwrap(ELMTransportReply(buffer: "708 04 62 F1 \(didLow) 41>"))
        }
        XCTAssertEqual(commands.count, 5)
        XCTAssertEqual(result.manufacturer, .text("A"))
        XCTAssertEqual(result.model, .text("A"))
        XCTAssertEqual(result.partNumber, .text("A"))
        XCTAssertEqual(result.softwareVersion, .text("A"))
        XCTAssertEqual(result.hardwareVersion, .text("A"))
        XCTAssertThrowsError(try ECUIdentificationPlan(recordID: "fixture", scope: scope, market: "A", transmission: "T",
            networkID: "N", session: session, routes: .production, networks: .production, catalog: .production))
    }
}
