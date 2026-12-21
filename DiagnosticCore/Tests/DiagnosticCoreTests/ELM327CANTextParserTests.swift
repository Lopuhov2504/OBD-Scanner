import XCTest
@testable import DiagnosticCore

final class ELM327CANTextParserTests: XCTestCase {
    func testStandard11BitFrame() throws {
        XCTAssertEqual(try ELM327CANTextParser.parseLine("7E8 03 62 F1 90 00 00 00 00"),
                       CANTextFrame(identifier: 0x7E8, data: [3, 0x62, 0xF1, 0x90, 0, 0, 0, 0]))
    }

    func testExtended29BitFrame() throws {
        XCTAssertEqual(try ELM327CANTextParser.parseLine("18DAF110 03 7F 22 31"),
                       CANTextFrame(identifier: 0x18DAF110, data: [3, 0x7F, 0x22, 0x31]))
    }

    func testTwoFramesArePreservedInOrder() throws {
        let frames = try ELM327CANTextParser.parseTranscript(
            "7E8 10 09 62 F1 90 41 42 43\n7E8 21 44 45 46 00 00 00 00")
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(frames[1].data[0], 0x21)
    }

    func testRejectsMissingCANHeader() {
        XCTAssertThrowsError(try ELM327CANTextParser.parseLine("03 62 F1 90")) {
            XCTAssertEqual($0 as? CANTextParseError, .invalidHeader)
        }
    }

    func testRejectsInvalidCANHeader() {
        XCTAssertThrowsError(try ELM327CANTextParser.parseLine("ZZZ 03 62")) {
            XCTAssertEqual($0 as? CANTextParseError, .invalidHeader)
        }
    }

    func testRejectsOversizedCANFrame() {
        XCTAssertThrowsError(try ELM327CANTextParser.parseLine(
            "7E8 00 01 02 03 04 05 06 07 08")) {
            XCTAssertEqual($0 as? CANTextParseError, .invalidLength)
        }
    }

    func testRejectsAdapterErrors() {
        XCTAssertThrowsError(try ELM327CANTextParser.parseLine("NO DATA")) {
            XCTAssertEqual($0 as? CANTextParseError, .adapterError)
        }
    }

    func testRejectsPromptAndCommandEcho() {
        XCTAssertThrowsError(try ELM327CANTextParser.parseTranscript(
            "AT H1\n7E8 03 62 F1 90")) {
            XCTAssertEqual($0 as? CANTextParseError, .invalidHeader)
        }
    }

    func testRejectsMalformedSecondLineRatherThanPartialResult() {
        XCTAssertThrowsError(try ELM327CANTextParser.parseTranscript(
            "7E8 03 62 F1 90\n7E8 GG 00"))
    }

    func testRejectsOutOfRange29BitIdentifier() {
        XCTAssertThrowsError(try ELM327CANTextParser.parseLine("FFFFFFFF 03 62 F1 90")) {
            XCTAssertEqual($0 as? CANTextParseError, .invalidHeader)
        }
    }
}
