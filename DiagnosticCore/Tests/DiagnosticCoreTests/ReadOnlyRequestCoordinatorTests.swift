import XCTest
@testable import DiagnosticCore

final class ReadOnlyRequestCoordinatorTests: XCTestCase {
    private func request(_ address: UInt32 = 0x7E8) -> DiagnosticRequest {
        DiagnosticRequest(responseAddress: address, service: 0x22, payload: [0xF1, 0x90], timeoutSeconds: 2)
    }

    func testIndependentECUsAndPositiveResponse() throws {
        var coordinator = ReadOnlyRequestCoordinator()
        try coordinator.begin(request(), now: 0)
        try coordinator.begin(request(0x7E9), now: 0)
        XCTAssertEqual(try coordinator.receive(address: 0x7E8, payload: [0x62, 0xF1, 0x90], now: 1), .positive([0xF1, 0x90]))
        XCTAssertFalse(coordinator.hasPending(address: 0x7E8))
        XCTAssertTrue(coordinator.hasPending(address: 0x7E9))
    }

    func testDuplicateRequestRejected() throws {
        var coordinator = ReadOnlyRequestCoordinator()
        try coordinator.begin(request(), now: 0)
        XCTAssertThrowsError(try coordinator.begin(request(), now: 1))
    }

    func testWriteServiceRejected() {
        var coordinator = ReadOnlyRequestCoordinator()
        XCTAssertThrowsError(try coordinator.begin(
            DiagnosticRequest(responseAddress: 0x7E8, service: 0x2E, payload: [0xF1, 0x90]), now: 0))
    }

    func testTimeoutAndCleanup() throws {
        var coordinator = ReadOnlyRequestCoordinator()
        try coordinator.begin(request(), now: 0)
        XCTAssertEqual(coordinator.expire(now: 2), [0x7E8])
        XCTAssertFalse(coordinator.hasPending(address: 0x7E8))
    }

    func testPendingResponseDoesNotCompleteRequest() throws {
        var coordinator = ReadOnlyRequestCoordinator()
        try coordinator.begin(request(), now: 0)
        XCTAssertNil(try coordinator.receive(address: 0x7E8, payload: [0x7F, 0x22, 0x78], now: 1))
        XCTAssertTrue(coordinator.hasPending(address: 0x7E8))
        XCTAssertEqual(try coordinator.receive(address: 0x7E8, payload: [0x62, 0xF1, 0x90], now: 2), .positive([0xF1, 0x90]))
    }

    func testWrongServiceDoesNotCompleteRequest() throws {
        var coordinator = ReadOnlyRequestCoordinator()
        try coordinator.begin(request(), now: 0)
        XCTAssertThrowsError(try coordinator.receive(address: 0x7E8, payload: [0x50, 0x03], now: 1))
        XCTAssertTrue(coordinator.hasPending(address: 0x7E8))
    }

    func testHardDeadlineCapsRepeatedPending() throws {
        var coordinator = ReadOnlyRequestCoordinator()
        try coordinator.begin(request(), now: 0)
        XCTAssertNil(try coordinator.receive(address: 0x7E8, payload: [0x7F, 0x22, 0x78], now: 1))
        XCTAssertNil(try coordinator.receive(address: 0x7E8, payload: [0x7F, 0x22, 0x78], now: 2))
        XCTAssertEqual(coordinator.expire(now: 6), [0x7E8])
    }
}
