import XCTest
@testable import DiagnosticCore

final class ServiceReplyCheckTests: XCTestCase {
    func testOnlySingleMatchingProbeCounts() {
        XCTAssertTrue(ServiceReplyCheck.probe([[0x7E,0]]))
        XCTAssertFalse(ServiceReplyCheck.probe([]))
        XCTAssertFalse(ServiceReplyCheck.probe([[0x7E]]))
        XCTAssertFalse(ServiceReplyCheck.probe([[0x7E,1]]))
        XCTAssertFalse(ServiceReplyCheck.probe([[0x7F,0x3E,0x11]]))
        XCTAssertFalse(ServiceReplyCheck.probe([[0x7E,0],[0x7E,0]]))
    }

    func testReadMustEchoIdentifierAndIncludeData() {
        let request: [UInt8] = [0x22,0x12,0x34]
        XCTAssertTrue(ServiceReplyCheck.matches(request,[0x62,0x12,0x34,1]))
        XCTAssertFalse(ServiceReplyCheck.matches(request,[0x62,0x12,0x34]))
        XCTAssertFalse(ServiceReplyCheck.matches(request,[0x62,0x12,0x35,1]))
        XCTAssertFalse(ServiceReplyCheck.matches(request,[0x7F,0x22,0x13]))
        XCTAssertFalse(ServiceReplyCheck.matches([],[]))
    }

    func testResponseEchoBoundaries() {
        XCTAssertFalse(ServiceReplyCheck.matches([0x10,3],[0x50,1]))
        XCTAssertFalse(ServiceReplyCheck.matches([0x2E,1,2,0],[0x6E,1,3]))
        XCTAssertFalse(ServiceReplyCheck.matches([0x31,1,2,3],[0x71,1,2]))
        XCTAssertFalse(ServiceReplyCheck.matches([0x31,1,2,3],[0x71,1,2,4]))
    }
}
