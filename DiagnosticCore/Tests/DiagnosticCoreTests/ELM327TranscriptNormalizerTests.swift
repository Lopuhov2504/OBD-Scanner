import XCTest
@testable import DiagnosticCore

final class ELM327TranscriptNormalizerTests: XCTestCase {
    func testRemovesMatchingCommandEchoAndPrompt() throws {
        let cleaned = try ELM327TranscriptNormalizer.normalize(
            "22 F1 90\r\n7E8 05 62 F1 90 41 42 00 00\r\n>",
            expectedCommand: "22F190")
        XCTAssertEqual(cleaned, "7E8 05 62 F1 90 41 42 00 00")
    }

    func testKeepsMultipleCANFrames() throws {
        let cleaned = try ELM327TranscriptNormalizer.normalize(
            "7E8 10 09 62 F1 90 41 42 43\r7E8 21 44 45 46 00 00 00 00\r>",
            expectedCommand: "22F190")
        XCTAssertEqual(try ELM327CANTextParser.parseTranscript(cleaned).count, 2)
    }

    func testRequiresCompletedPrompt() {
        XCTAssertThrowsError(try ELM327TranscriptNormalizer.normalize(
            "7E8 03 62 F1 90", expectedCommand: "22F190")) {
            XCTAssertEqual($0 as? TranscriptNormalizationError, .missingPrompt)
        }
    }

    func testRejectsExtraDataAfterPrompt() {
        XCTAssertThrowsError(try ELM327TranscriptNormalizer.normalize(
            "7E8 03 62 F1 90>7E8 03 62 F1 90", expectedCommand: "22F190")) {
            XCTAssertEqual($0 as? TranscriptNormalizationError, .unexpectedTrailingData)
        }
    }

    func testRejectsAdapterErrorsRatherThanDroppingThem() {
        XCTAssertThrowsError(try ELM327TranscriptNormalizer.normalize(
            "NO DATA\r>", expectedCommand: "22F190")) {
            XCTAssertEqual($0 as? CANTextParseError, .adapterError)
        }
    }

    func testRejectsUnknownEcho() {
        XCTAssertThrowsError(try ELM327TranscriptNormalizer.normalize(
            "AT H1\r7E8 03 62 F1 90\r>", expectedCommand: "22F190"))
    }

    func testRejectsNoFrames() {
        XCTAssertThrowsError(try ELM327TranscriptNormalizer.normalize(
            "22F190\r>", expectedCommand: "22F190")) {
            XCTAssertEqual($0 as? TranscriptNormalizationError, .noCANFrames)
        }
    }
}
