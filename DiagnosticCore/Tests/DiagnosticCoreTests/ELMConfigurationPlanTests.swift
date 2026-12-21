import XCTest
@testable import DiagnosticCore

final class ELMConfigurationPlanTests: XCTestCase {
    private let route = VerifiedECURoute(id: "fixture", brand: "Example", model: "Prototype",
        requestCANID: 0x7E0, responseCANID: 0x7E8, evidence: "synthetic fixture only")
    private let adapter = AdapterCapabilities(supportsCAN: true,
        supportsISO15765FlowControl: true, receivesCANIdentifiers: true,
        canSelectRequestHeader: true)

    func testPlan() throws {
        let plan = try ELMConfigurationPlan(observation: ELMProtocolObservation(reply: "6"),
            route: route, catalog: VerifiedECURouteCatalog(routes: [route]), adapter: adapter)
        XCTAssertEqual(plan.commands, ["ATE0", "ATL0", "ATS1", "ATH1", "ATCFC0", "ATCAF0", "ATSH7E0",
            "ATCRA7E8", "ATFCSH7E0", "ATFCSD300000", "ATFCSM1", "ATCFC1"])
    }

    func testExplicit29BitFlowControlRouteAndSeparation() throws {
        let extendedRoute = VerifiedECURoute(id: "fixture29", brand: "Example", model: "Prototype",
            requestCANID: 0x18DA10F1, responseCANID: 0x18DAF110, evidence: "synthetic fixture only")
        let extendedAdapter = AdapterCapabilities(supportsCAN: true, supportsExtendedCAN: true,
            supportsISO15765FlowControl: true, receivesCANIdentifiers: true, canSelectRequestHeader: true)
        let catalog = try VerifiedECURouteCatalog(routes: [extendedRoute])
        let observation = try ELMProtocolObservation(reply: "7")
        let plan = try ELMConfigurationPlan(observation: observation, route: extendedRoute,
            catalog: catalog, adapter: extendedAdapter, flowControlSeparationCode: 0xF1)
        XCTAssertEqual(Array(plan.commands.suffix(6)),
            ["ATSH18DA10F1", "ATCRA18DAF110", "ATFCSH18DA10F1", "ATFCSD3000F1", "ATFCSM1", "ATCFC1"])
        XCTAssertThrowsError(try ELMConfigurationPlan(observation: observation, route: extendedRoute,
            catalog: catalog, adapter: extendedAdapter, flowControlSeparationCode: 0x80))
    }

    func testUnverifiedAdapter() throws {
        XCTAssertThrowsError(try ELMConfigurationPlan(observation: ELMProtocolObservation(reply: "6"),
            route: route, catalog: VerifiedECURouteCatalog(routes: [route]), adapter: nil)) {
            XCTAssertEqual($0 as? AdapterGateError, .unverifiedAdapter)
        }
    }

    func testExtendedProtocolRequiresExtendedCapability() throws {
        XCTAssertThrowsError(try ELMConfigurationPlan(observation: ELMProtocolObservation(reply: "7"),
            route: route, catalog: VerifiedECURouteCatalog(routes: [route]), adapter: adapter)) {
            XCTAssertEqual($0 as? AdapterGateError, .extendedCANUnsupported)
        }
    }

    func testAcknowledgements() throws {
        for body in ["OK", "\rOK\r", "ATSH 7E0\rOK\r"] {
            try ELMConfigurationPlan.validateAcknowledgement(body, command: "ATSH7E0")
        }
    }

    func testRejectUnexpectedReplies() {
        for body in ["", "?", "ERROR", "OK\rERROR", "OK\rOK", "ATSH7E1\rOK", "OK>", "NO DATA"] {
            XCTAssertThrowsError(try ELMConfigurationPlan.validateAcknowledgement(body, command: "ATSH7E0"))
        }
    }
}
