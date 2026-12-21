import XCTest
@testable import DiagnosticCore

final class LegacyLiveValidationTests: XCTestCase {
    func testLivePayloadWidths() throws {
        let observation = try ELMProtocolObservation(reply: "A5")
        let examples: [(UInt8, String, [UInt8])] = [
            (0x04, "410480", [0x80]), (0x05, "41055A", [0x5A]),
            (0x06, "410680", [0x80]), (0x07, "410780", [0x80]),
            (0x0B, "410B64", [0x64]), (0x0C, "410C1AF8", [0x1A,0xF8]),
            (0x0D, "410D32", [0x32]), (0x0F, "410F50", [0x50]),
            (0x10, "41100100", [1,0]), (0x11, "411180", [0x80]),
            (0x2F, "412F80", [0x80]), (0x42, "41423039", [0x30,0x39]),
            (0x5C, "415C64", [0x64])
        ]
        for (pid, reply, expected) in examples {
            XCTAssertEqual(try LegacyOBDExchange.singleValue(body: reply, pid: pid, observation: observation), expected)
            XCTAssertThrowsError(try LegacyOBDExchange.singleValue(body: reply + "00", pid: pid, observation: observation))
        }
    }

    func testConflictingRespondersAndNoData() throws {
        let observation = try ELMProtocolObservation(reply: "3")
        XCTAssertEqual(try LegacyOBDExchange.singleValue(body: "41055A\r41055A", pid: 5, observation: observation), [0x5A])
        XCTAssertThrowsError(try LegacyOBDExchange.singleValue(body: "41055A\r41055B", pid: 5, observation: observation)) {
            XCTAssertEqual($0 as? LegacyOBDExchangeError, .ambiguousResponders)
        }
        XCTAssertThrowsError(try LegacyOBDExchange.singleValue(body: "0105\rNO DATA", pid: 5, observation: observation)) {
            XCTAssertEqual($0 as? LegacyOBDExchangeError, .noData)
        }
    }
}
