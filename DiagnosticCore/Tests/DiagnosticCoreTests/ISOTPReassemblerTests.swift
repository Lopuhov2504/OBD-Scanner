import XCTest
@testable import DiagnosticCore

final class ISOTPReassemblerTests: XCTestCase {
    func testSingleFrame() throws {
        var decoder = ISOTPReassembler()
        XCTAssertEqual(try decoder.consume([0x03, 0x62, 0xF1, 0x90, 0, 0, 0, 0]),
                       [0x62, 0xF1, 0x90])
    }

    func testMultiFrame() throws {
        var decoder = ISOTPReassembler()
        XCTAssertNil(try decoder.consume([0x10, 0x0A, 0x62, 0xF1, 0x90, 0x41, 0x42, 0x43]))
        XCTAssertEqual(try decoder.consume([0x21, 0x44, 0x45, 0x46, 0x47, 0x00, 0x00, 0x00]),
                       [0x62, 0xF1, 0x90, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47])
    }

    func testWrongSequenceRejectedAndReset() throws {
        var decoder = ISOTPReassembler()
        XCTAssertNil(try decoder.consume([0x10, 0x09, 1, 2, 3, 4, 5, 6]))
        XCTAssertThrowsError(try decoder.consume([0x22, 7, 8, 9]))
        XCTAssertThrowsError(try decoder.consume([0x21, 7, 8, 9]))
    }

    func testConsecutiveWithoutFirstRejected() {
        var decoder = ISOTPReassembler()
        XCTAssertThrowsError(try decoder.consume([0x21, 1, 2, 3]))
    }

    func testInvalidLengthRejected() {
        var decoder = ISOTPReassembler()
        XCTAssertThrowsError(try decoder.consume([0x07, 1, 2]))
        XCTAssertThrowsError(try decoder.consume([0x10, 0x07, 1, 2, 3, 4, 5, 6]))
    }
}
