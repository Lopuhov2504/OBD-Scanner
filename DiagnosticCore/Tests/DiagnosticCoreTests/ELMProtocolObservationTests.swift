import XCTest
@testable import DiagnosticCore

final class ELMProtocolObservationTests: XCTestCase {
    func testAutomatic11BitCAN() throws {
        let observation = try ELMProtocolObservation(reply: "ATDPN\rA6\r")
        XCTAssertEqual(observation.selectedProtocol, .can11Bit500)
        XCTAssertTrue(observation.automaticallySelected)
        XCTAssertEqual(observation.selectedProtocol.identifierBits, 11)
    }

    func testManual29BitCAN() throws {
        let observation = try ELMProtocolObservation(reply: "7")
        XCTAssertEqual(observation.selectedProtocol, .can29Bit500)
        XCTAssertFalse(observation.automaticallySelected)
        XCTAssertEqual(observation.selectedProtocol.identifierBits, 29)
    }

    func testLegacyProtocols() throws {
        for code in ["1", "2", "3", "4", "5"] {
            let observation = try ELMProtocolObservation(reply: code)
            XCTAssertFalse(observation.selectedProtocol.isStandardOBDCAN)
            XCTAssertNil(observation.selectedProtocol.identifierBits)
        }
    }

    func testRemainingStandardCANProtocols() throws {
        XCTAssertEqual(try ELMProtocolObservation(reply: "A8").selectedProtocol.identifierBits, 11)
        XCTAssertEqual(try ELMProtocolObservation(reply: "a9").selectedProtocol.identifierBits, 29)
    }

    func testJ1939IsNotMistakenForStandardOBD() throws {
        XCTAssertEqual(try ELMProtocolObservation(reply: "A").selectedProtocol, .j1939)
        XCTAssertEqual(try ELMProtocolObservation(reply: "AA").selectedProtocol, .j1939)
        XCTAssertFalse(try ELMProtocolObservation(reply: "A").selectedProtocol.isStandardOBDCAN)
    }

    func testMalformedReplies() {
        for reply in ["", "NO DATA", "?", "A0", "A6\rA7", "A6>", "D", "A66"] {
            XCTAssertThrowsError(try ELMProtocolObservation(reply: reply))
        }
    }

    func testAutomaticNotYetSelected() throws {
        let observation = try ELMProtocolObservation(reply: "0")
        XCTAssertEqual(observation.selectedProtocol, .automatic)
        XCTAssertFalse(observation.selectedProtocol.isStandardOBDCAN)
    }
}
