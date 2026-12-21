import XCTest
@testable import DiagnosticCore

final class ReadOnlyELMResponseBridgeTests: XCTestCase {
    private let route = VerifiedECURoute(id: "verified-test", brand: "Example", model: "Prototype",
        requestCANID: 0x7E0, responseCANID: 0x7E8, evidence: "synthetic test fixture")
    private let adapter = AdapterCapabilities(supportsCAN: true,
        supportsISO15765FlowControl: true, receivesCANIdentifiers: true,
        canSelectRequestHeader: true)

    private func request(address: UInt32 = 0x7E8) -> DiagnosticRequest {
        DiagnosticRequest(responseAddress: address, service: 0x22, payload: [0xF1, 0x90])
    }

    func testReadOnlySingleFrameFromCompletedELMTranscript() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertEqual(try bridge.receiveCompletedTranscript(
            "7E8 05 62 F1 90 41 42 00 00", now: 0.5),
            .positive([0xF1, 0x90, 0x41, 0x42]))
        XCTAssertEqual(bridge.state, .identified(0x7E8))
    }

    func testRejectsResponseAddressMismatchBeforeStarting() {
        var bridge = ReadOnlyELMResponseBridge()
        XCTAssertThrowsError(try bridge.begin(request: request(address: 0x7E9),
            route: route, adapter: adapter, now: 0)) {
            XCTAssertEqual($0 as? BridgeError, .responseAddressMismatch)
        }
    }

    func testRejectsUnknownAdapter() {
        var bridge = ReadOnlyELMResponseBridge()
        XCTAssertThrowsError(try bridge.begin(request: request(), route: route,
            adapter: nil, now: 0)) {
            XCTAssertEqual($0 as? AdapterGateError, .unverifiedAdapter)
        }
    }

    func testRejectsUnrelatedCANAddress() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertThrowsError(try bridge.receiveCompletedTranscript(
            "7E9 05 62 F1 90 41 42 00 00", now: 0.5)) {
            XCTAssertEqual($0 as? BridgeError, .unexpectedCANIdentifier)
        }
    }

    func testRejectsUnframedPayload() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertThrowsError(try bridge.receiveCompletedTranscript(
            "05 62 F1 90 41 42", now: 0.5))
    }

    func testRejectsUnsolicitedTranscript() {
        var bridge = ReadOnlyELMResponseBridge()
        XCTAssertThrowsError(try bridge.receiveCompletedTranscript(
            "7E8 05 62 F1 90 41 42 00 00", now: 0)) {
            XCTAssertEqual($0 as? BridgeError, .noActiveRequest)
        }
    }

    func testCancellationPreventsLateResponse() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        bridge.cancel()
        XCTAssertThrowsError(try bridge.receiveCompletedTranscript(
            "7E8 05 62 F1 90 41 42 00 00", now: 0.5))
    }

    func testWriteServiceIsRejected() {
        var bridge = ReadOnlyELMResponseBridge()
        XCTAssertThrowsError(try bridge.begin(request: DiagnosticRequest(
            responseAddress: 0x7E8, service: 0x2E, payload: [0xF1, 0x90]),
            route: route, adapter: adapter, now: 0))
    }

    func testMultiFrameResponseReassembles() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        let result = try bridge.receiveCompletedTranscript(
            "7E8 10 09 62 F1 90 41 42 43\n7E8 21 44 45 46 00 00 00 00", now: 0.5)
        XCTAssertEqual(result, .positive([0xF1, 0x90, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46]))
    }
    func testCannotReplaceOutstandingReadRequest() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertThrowsError(try bridge.begin(request: request(), route: route,
            adapter: adapter, now: 0.1)) {
            XCTAssertEqual($0 as? BridgeError, .requestAlreadyActive)
        }
        XCTAssertEqual(bridge.state, .awaitingReadOnlyResponse(0x7E8))
    }

    func testCanBeginAgainAfterCompletedResponse() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        _ = try bridge.receiveCompletedTranscript("7E8 05 62 F1 90 41 42 00 00", now: 0.5)
        XCTAssertNoThrow(try bridge.begin(request: request(), route: route,
            adapter: adapter, now: 1))
    }

    func testCanBeginAgainAfterCancel() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        bridge.cancel()
        XCTAssertNoThrow(try bridge.begin(request: request(), route: route,
            adapter: adapter, now: 1))
    }

    func testELMCommandReplyWithEchoAndPrompt() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        let result = try bridge.receiveELMCommandReply(
            "22F190\\r7E8 05 62 F1 90 41 42 00 00\\r>",
            expectedCommand: "22F190", now: 0.5)
        XCTAssertEqual(result, .positive([0xF1, 0x90, 0x41, 0x42]))
    }

    func testELMCommandReplyRejectsIncompletePrompt() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertThrowsError(try bridge.receiveELMCommandReply(
            "7E8 05 62 F1 90 41 42 00 00",
            expectedCommand: "22F190", now: 0.5)) {
            XCTAssertEqual($0 as? TranscriptNormalizationError, .missingPrompt)
        }
    }

    func testELMCommandReplyReassemblesMultipleCANFrames() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        let result = try bridge.receiveELMCommandReply(
            "22F190\r7E8 10 09 62 F1 90 41 42 43\r7E8 21 44 45 46 00 00 00 00\r>",
            expectedCommand: "22F190", now: 0.5)
        XCTAssertEqual(result, .positive([0xF1, 0x90, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46]))
    }

    func testELMCommandReplyRejectsWrongECUAddress() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertThrowsError(try bridge.receiveELMCommandReply(
            "7E9 05 62 F1 90 41 42 00 00\r>",
            expectedCommand: "22F190", now: 0.5)) {
            XCTAssertEqual($0 as? BridgeError, .unexpectedCANIdentifier)
        }
    }
    func testELMCommandReplyRejectsAdapterNoData() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertThrowsError(try bridge.receiveELMCommandReply(
            "NO DATA\\r>", expectedCommand: "22F190", now: 0.5)) {
            XCTAssertEqual($0 as? CANTextParseError, .adapterError)
        }
    }

    func testELMCommandReplyRejectsUnexpectedSecondPrompt() throws {
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request(), route: route, adapter: adapter, now: 0)
        XCTAssertThrowsError(try bridge.receiveELMCommandReply(
            "7E8 05 62 F1 90 41 42 00 00>>",
            expectedCommand: "22F190", now: 0.5)) {
            XCTAssertEqual($0 as? TranscriptNormalizationError, .unexpectedTrailingData)
        }
    }
}
