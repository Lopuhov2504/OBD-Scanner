import XCTest
@testable import DiagnosticCore

final class CANAddressingPlanTests: XCTestCase {
    private func route(_ request: UInt32, _ response: UInt32) -> VerifiedECURoute {
        VerifiedECURoute(id: "fixture", brand: "Example", model: "Prototype",
            requestCANID: request, responseCANID: response, evidence: "synthetic fixture only")
    }

    func testStandardAddressing() throws {
        let target = route(0x7E0, 0x7E8)
        let plan = try CANAddressingPlan(observation: ELMProtocolObservation(reply: "A6"),
            route: target, catalog: VerifiedECURouteCatalog(routes: [target]))
        XCTAssertEqual(plan.identifierBits, 11)
        XCTAssertEqual(plan.requestHeader, "7E0")
        XCTAssertEqual(plan.responseHeader, "7E8")
    }

    func testExtendedAddressing() throws {
        let target = route(0x18DA10F1, 0x18DAF110)
        let plan = try CANAddressingPlan(observation: ELMProtocolObservation(reply: "7"),
            route: target, catalog: VerifiedECURouteCatalog(routes: [target]))
        XCTAssertEqual(plan.identifierBits, 29)
        XCTAssertEqual(plan.requestHeader, "18DA10F1")
        XCTAssertEqual(plan.responseHeader, "18DAF110")
    }

    func testExtendedAddressRejectedOnStandardCAN() throws {
        let target = route(0x18DA10F1, 0x18DAF110)
        let catalog = try VerifiedECURouteCatalog(routes: [target])
        XCTAssertThrowsError(try CANAddressingPlan(observation: ELMProtocolObservation(reply: "6"),
            route: target, catalog: catalog)) {
            XCTAssertEqual($0 as? CANAddressingPlanError, .addressOutOfRange)
        }
    }

    func testUnregisteredRouteRejected() throws {
        XCTAssertThrowsError(try CANAddressingPlan(observation: ELMProtocolObservation(reply: "6"),
            route: route(0x7E0, 0x7E8), catalog: .empty)) {
            XCTAssertEqual($0 as? CANAddressingPlanError, .routeNotRegistered)
        }
    }

    func testLegacyProtocolCannotConfigureCAN() throws {
        let target = route(0x7E0, 0x7E8)
        let catalog = try VerifiedECURouteCatalog(routes: [target])
        for code in ["1", "2", "3", "4", "5", "0", "A", "B", "C"] {
            XCTAssertThrowsError(try CANAddressingPlan(observation: ELMProtocolObservation(reply: code),
                route: target, catalog: catalog)) {
                XCTAssertEqual($0 as? CANAddressingPlanError, .unsupportedProtocol)
            }
        }
    }

    func testTransportClassification() {
        XCTAssertEqual(DiagnosticTransportFamily(protocol: .iso9141), .iso9141)
        XCTAssertEqual(DiagnosticTransportFamily(protocol: .kwpSlow), .kwp2000)
        XCTAssertEqual(DiagnosticTransportFamily(protocol: .kwpFast), .kwp2000)
        XCTAssertEqual(DiagnosticTransportFamily(protocol: .j1850VPW), .j1850)
        XCTAssertEqual(DiagnosticTransportFamily(protocol: .can29Bit250), .iso15765CAN)
        XCTAssertEqual(DiagnosticTransportFamily(protocol: .j1939), .unsupported)
    }
}
