import XCTest
@testable import DiagnosticCore

final class ELMTransportReplyTests: XCTestCase {
    func testPartialReply() {
        XCTAssertNil(ELMTransportReply(buffer: "41 00"))
    }

    func testCompleteReply() throws {
        let reply = try XCTUnwrap(ELMTransportReply(buffer: "41 00\r>"))
        XCTAssertEqual(reply.body, "41 00\r")
        XCTAssertEqual(reply.completeTranscript, "41 00\r>")
        XCTAssertFalse(reply.hasUnexpectedTrailingData)
    }

    func testWhitespaceAfterPrompt() throws {
        let reply = try XCTUnwrap(ELMTransportReply(buffer: "OK>\r\n"))
        XCTAssertFalse(reply.hasUnexpectedTrailingData)
    }

    func testRejectsSecondPromptAndTrailingReply() throws {
        XCTAssertTrue(try XCTUnwrap(ELMTransportReply(buffer: "OK>>")).hasUnexpectedTrailingData)
        XCTAssertTrue(try XCTUnwrap(ELMTransportReply(buffer: "OK>41 00")).hasUnexpectedTrailingData)
    }
}
