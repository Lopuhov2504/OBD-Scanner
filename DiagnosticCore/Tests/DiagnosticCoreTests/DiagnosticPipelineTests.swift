import XCTest
@testable import DiagnosticCore

final class DiagnosticPipelineTests: XCTestCase {
    func testSingleFrameRead() throws {
        var pipeline = DiagnosticPipeline()
        try pipeline.begin(DiagnosticRequest(responseAddress: 0x7E8, service: 0x22, payload: [0xF1, 0x90]), now: 0)
        let result = try pipeline.receive(address: 0x7E8, canData: [0x05, 0x62, 0xF1, 0x90, 0x41, 0x42, 0, 0], now: 1)
        XCTAssertEqual(result, .positive([0xF1, 0x90, 0x41, 0x42]))
        XCTAssertFalse(pipeline.hasPending(address: 0x7E8))
    }

    func testInterleavedResponsesStayIsolatedByAddress() throws {
        var pipeline = DiagnosticPipeline()
        try pipeline.begin(DiagnosticRequest(responseAddress: 0x7E8, service: 0x22, payload: [0xF1, 0x90]), now: 0)
        try pipeline.begin(DiagnosticRequest(responseAddress: 0x7E9, service: 0x22, payload: [0xF1, 0x90]), now: 0)
        XCTAssertNil(try pipeline.receive(address: 0x7E8,
            canData: [0x10, 0x09, 0x62, 0xF1, 0x90, 0x41, 0x42, 0x43], now: 1))
        XCTAssertEqual(try pipeline.receive(address: 0x7E9,
            canData: [0x03, 0x62, 0xF1, 0x90, 0, 0, 0, 0], now: 1),
            .positive([0xF1, 0x90]))
        XCTAssertEqual(try pipeline.receive(address: 0x7E8,
            canData: [0x21, 0x44, 0x45, 0x46, 0, 0, 0, 0], now: 1.5),
            .positive([0xF1, 0x90, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46]))
    }

    func testExpiredRequestCannotConsumeResponse() throws {
        var pipeline = DiagnosticPipeline()
        try pipeline.begin(DiagnosticRequest(responseAddress: 0x7E8, service: 0x22, payload: [0xF1, 0x90], timeoutSeconds: 1), now: 0)
        XCTAssertEqual(pipeline.expire(now: 2), [0x7E8])
        XCTAssertThrowsError(try pipeline.receive(address: 0x7E8,
            canData: [0x03, 0x62, 0xF1, 0x90], now: 2))
    }

    func testCancelAllClearsMultipleECUs() throws {
        var pipeline = DiagnosticPipeline()
        try pipeline.begin(DiagnosticRequest(responseAddress: 0x7E8, service: 0x22, payload: []), now: 0)
        try pipeline.begin(DiagnosticRequest(responseAddress: 0x7E9, service: 0x22, payload: []), now: 0)
        pipeline.cancelAll()
        XCTAssertFalse(pipeline.hasPending(address: 0x7E8))
        XCTAssertFalse(pipeline.hasPending(address: 0x7E9))
    }
}
