import XCTest
@testable import DiagnosticCore

final class ECUDiscoveryTests: XCTestCase {
    private func route(id: String = "approved-1", response: UInt32 = 0x7E8,
                       evidence: String = "approved bench capture") -> VerifiedECURoute {
        VerifiedECURoute(id: id, brand: "Example", model: "Prototype",
                         requestCANID: 0x7E0, responseCANID: response, evidence: evidence)
    }

    func testDefaultCatalogDoesNotInventRoutes() {
        XCTAssertTrue(VerifiedECURouteCatalog.empty.routes.isEmpty)
        XCTAssertTrue(VerifiedECURouteCatalog.empty.routes(brand: "Jeep", model: "Any").isEmpty)
    }

    func testValidVerifiedRouteCanBeLookedUp() throws {
        let catalog = try VerifiedECURouteCatalog(routes: [route()])
        XCTAssertEqual(catalog.routes(brand: "EXAMPLE", model: "prototype").count, 1)
        XCTAssertTrue(catalog.routes(brand: "Example", model: "Other").isEmpty)
    }

    func testRequiresNonEmptyEvidence() {
        XCTAssertThrowsError(try VerifiedECURouteCatalog(routes: [route(evidence: "  ")])) {
            XCTAssertEqual($0 as? RouteValidationError, .emptyField)
        }
    }

    func testRejectsDuplicateResponseAddresses() {
        XCTAssertThrowsError(try VerifiedECURouteCatalog(routes: [
            route(), route(id: "approved-2")
        ])) {
            XCTAssertEqual($0 as? RouteValidationError, .duplicateResponseAddress(0x7E8))
        }
    }

    func testRejectsCANAddressOutside29BitRange() {
        let invalid = VerifiedECURoute(id: "x", brand: "Example", model: "Prototype",
                                       requestCANID: 0x20000000, responseCANID: 0x7E8,
                                       evidence: "approved capture")
        XCTAssertThrowsError(try VerifiedECURouteCatalog(routes: [invalid])) {
            XCTAssertEqual($0 as? RouteValidationError, .invalidCANAddress)
        }
    }

    func testPositiveReadOnlyResponseRecordsDiscovery() throws {
        var session = ECUDiscoverySession()
        let read = DiagnosticRequest(responseAddress: 0x7E8, service: 0x22, payload: [0xF1, 0x90])
        try session.beginRead(read, now: 0)
        XCTAssertEqual(session.state, .awaitingReadOnlyResponse(0x7E8))
        XCTAssertEqual(try session.consume(address: 0x7E8,
            canData: [0x05, 0x62, 0xF1, 0x90, 0x41, 0x42, 0, 0], now: 0.5),
            .positive([0xF1, 0x90, 0x41, 0x42]))
        XCTAssertEqual(session.state, .identified(0x7E8))
    }

    func testNegativeResponseDoesNotMarkECUIdentified() throws {
        var session = ECUDiscoverySession()
        try session.beginRead(DiagnosticRequest(responseAddress: 0x7E8, service: 0x22,
                                                 payload: [0xF1, 0x90]), now: 0)
        XCTAssertEqual(try session.consume(address: 0x7E8,
            canData: [0x03, 0x7F, 0x22, 0x31, 0, 0, 0, 0], now: 0.5), .negative(0x31))
        XCTAssertEqual(session.state, .rejected(0x7E8))
    }

    func testReadOnlySessionRejectsWriteServices() {
        var session = ECUDiscoverySession()
        XCTAssertThrowsError(try session.beginRead(DiagnosticRequest(
            responseAddress: 0x7E8, service: 0x2E, payload: [0xF1, 0x90]), now: 0))
        XCTAssertEqual(session.state, .notStarted)
    }

    func testTimeoutIsNotSuccess() throws {
        var session = ECUDiscoverySession()
        try session.beginRead(DiagnosticRequest(responseAddress: 0x7E8,
            service: 0x22, payload: [0xF1, 0x90], timeoutSeconds: 1), now: 0)
        XCTAssertEqual(session.expire(now: 2), [0x7E8])
        XCTAssertEqual(session.state, .timedOut(0x7E8))
    }

    func testCancellationClearsInFlightRequest() throws {
        var session = ECUDiscoverySession()
        try session.beginRead(DiagnosticRequest(responseAddress: 0x7E8,
            service: 0x22, payload: [0xF1, 0x90]), now: 0)
        session.cancel()
        XCTAssertEqual(session.state, .notStarted)
        XCTAssertThrowsError(try session.consume(address: 0x7E8,
            canData: [0x03, 0x62, 0xF1, 0x90], now: 0.5))
    }
}
