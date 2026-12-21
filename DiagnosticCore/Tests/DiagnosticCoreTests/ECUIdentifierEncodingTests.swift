import XCTest
@testable import DiagnosticCore

final class ECUIdentifierEncodingTests: XCTestCase {
    func testPartNumberPreservesLeadingZeros() throws {
        XCTAssertEqual(try ECUIdentifierEncoding.ascii.decode(Array("0012-A".utf8)), "0012-A")
        XCTAssertEqual(try ECUIdentifierEncoding.asciiWithTrailingPadding(0).decode([48,49,0,0]), "01")
        XCTAssertEqual(try ECUIdentifierEncoding.hexadecimal.decode([0,0xAB]), "00AB")
    }
    func testRejectsUnspecifiedOrInteriorPadding() throws {
        XCTAssertThrowsError(try ECUIdentifierEncoding.ascii.decode([65,0]))
        XCTAssertThrowsError(try ECUIdentifierEncoding.asciiWithTrailingPadding(0).decode([65,0,66]))
        XCTAssertThrowsError(try ECUIdentifierEncoding.asciiWithTrailingPadding(65).decode([65,65]))
        XCTAssertThrowsError(try ECUIdentifierEncoding.ascii.decode([]))
        XCTAssertThrowsError(try ECUIdentifierEncoding.ascii.decode(Array(repeating: 65, count: 129)))
    }
}
