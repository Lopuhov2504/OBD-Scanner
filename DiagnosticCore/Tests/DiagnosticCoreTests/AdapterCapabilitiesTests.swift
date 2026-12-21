import XCTest
@testable import DiagnosticCore

final class AdapterCapabilitiesTests: XCTestCase {
    private let route = VerifiedECURoute(id: "bench", brand: "Example", model: "Prototype",
        requestCANID: 0x7E0, responseCANID: 0x7E8, evidence: "independent bench capture")

    private func adapter(can: Bool = true, flow: Bool = true,
                         identifiers: Bool = true, header: Bool = true,
                         extended: Bool = false) -> AdapterCapabilities {
        AdapterCapabilities(supportsCAN: can, supportsExtendedCAN: extended,
            supportsISO15765FlowControl: flow, receivesCANIdentifiers: identifiers,
            canSelectRequestHeader: header)
    }

    func testMissingAdapterFailsClosed() {
        XCTAssertThrowsError(try AdvancedDiagnosticGate.validate(adapter: nil, route: route)) {
            XCTAssertEqual($0 as? AdapterGateError, .unverifiedAdapter)
        }
    }

    func testMissingRouteFailsClosed() {
        XCTAssertThrowsError(try AdvancedDiagnosticGate.validate(adapter: adapter(), route: nil)) {
            XCTAssertEqual($0 as? AdapterGateError, .missingVerifiedRoute)
        }
    }

    func testMissingCANRejected() {
        XCTAssertThrowsError(try AdvancedDiagnosticGate.validate(adapter: adapter(can: false), route: route)) {
            XCTAssertEqual($0 as? AdapterGateError, .missingCAN)
        }
    }

    func testMissingFlowControlRejected() {
        XCTAssertThrowsError(try AdvancedDiagnosticGate.validate(adapter: adapter(flow: false), route: route)) {
            XCTAssertEqual($0 as? AdapterGateError, .missingFlowControl)
        }
    }

    func testMissingCANIdentifierVisibilityRejected() {
        XCTAssertThrowsError(try AdvancedDiagnosticGate.validate(adapter: adapter(identifiers: false), route: route)) {
            XCTAssertEqual($0 as? AdapterGateError, .missingCANIdentifiers)
        }
    }

    func testMissingHeaderSelectionRejected() {
        XCTAssertThrowsError(try AdvancedDiagnosticGate.validate(adapter: adapter(header: false), route: route)) {
            XCTAssertEqual($0 as? AdapterGateError, .missingHeaderSelection)
        }
    }

    func testStandardCANRouteAllowedWithVerifiedCapabilities() throws {
        XCTAssertNoThrow(try AdvancedDiagnosticGate.validate(adapter: adapter(), route: route))
    }

    func testExtendedCANRequiresExplicitSupport() {
        let extendedRoute = VerifiedECURoute(id: "extended", brand: "Example",
            model: "Prototype", requestCANID: 0x18DA10F1, responseCANID: 0x18DAF110,
            evidence: "independent bench capture")
        XCTAssertThrowsError(try AdvancedDiagnosticGate.validate(adapter: adapter(), route: extendedRoute)) {
            XCTAssertEqual($0 as? AdapterGateError, .extendedCANUnsupported)
        }
        XCTAssertNoThrow(try AdvancedDiagnosticGate.validate(adapter: adapter(extended: true), route: extendedRoute))
    }

    func testCapabilityEvidenceMustBeDocumented() {
        let record = AdapterVerificationRecord(adapterIdentifier: "  ", observedAt: Date(),
            evidence: "bench", capabilities: adapter())
        XCTAssertFalse(record.isDocumented)
    }
}
