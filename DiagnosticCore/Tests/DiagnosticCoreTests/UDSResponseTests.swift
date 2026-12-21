import XCTest
@testable import DiagnosticCore

final class UDSResponseTests: XCTestCase {
    func testReadDIDResponse() throws {
        XCTAssertEqual(try UDSDecoder.readDID([0x62, 0xF1, 0x90, 0x41, 0x42], did: 0xF190), [0x41, 0x42])
    }

    func testWrongDIDRejected() {
        XCTAssertThrowsError(try UDSDecoder.readDID([0x62, 0xF1, 0x91, 0x41], did: 0xF190))
    }

    func testWrongServiceRejected() {
        XCTAssertThrowsError(try UDSDecoder.decode([0x50, 0x03], requestService: 0x22))
    }

    func testPendingIsNotSuccess() throws {
        XCTAssertEqual(try UDSDecoder.decode([0x7F, 0x22, 0x78], requestService: 0x22),
                       .negative(requestService: 0x22, code: 0x78))
    }

    func testTruncatedNegativeRejected() {
        XCTAssertThrowsError(try UDSDecoder.decode([0x7F, 0x22], requestService: 0x22))
    }

    func testNegativeForOtherRequestRejected() {
        XCTAssertThrowsError(try UDSDecoder.decode([0x7F, 0x19, 0x31], requestService: 0x22))
    }

    func testEmptyRejected() {
        XCTAssertThrowsError(try UDSDecoder.decode([], requestService: 0x22))
    }
}
