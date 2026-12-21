import Foundation
import XCTest
@testable import DiagnosticCore

final class LegacyOBDExchangeTests: XCTestCase {
    func testAllLegacyProtocols() async throws {
        for code in ["3", "A4", "5"] {
            let observation = try ELMProtocolObservation(reply: code)
            let result = try await LegacyOBDExchange.read(pid: 0x0C, observation: observation) { command in
                XCTAssertEqual(command, "010C")
                return try XCTUnwrap(ELMTransportReply(buffer: "010C\r41 0C 1A F8\r>"))
            }
            XCTAssertEqual(result, [[0x1A, 0xF8]])
        }
    }

    func testMultipleStandardResponders() throws {
        let observation = try ELMProtocolObservation(reply: "3")
        XCTAssertEqual(try LegacyOBDExchange.decode(body: "4100BE1FA813\r410080000001",
            pid: 0, observation: observation), [[0xBE, 0x1F, 0xA8, 0x13], [0x80, 0, 0, 1]])
    }

    func testMalformedAndWrongResponses() throws {
        let observation = try ELMProtocolObservation(reply: "4")
        for body in ["NO DATA", "410C1A", "410D1AF8", "410C1AF8\rERROR", "7F0112", "410C1AF8>"] {
            XCTAssertThrowsError(try LegacyOBDExchange.decode(body: body, pid: 0x0C, observation: observation))
        }
    }

    func testUnsupportedRequests() throws {
        XCTAssertThrowsError(try LegacyOBDExchange.command(pid: 0x0C,
            observation: ELMProtocolObservation(reply: "6")))
        XCTAssertThrowsError(try LegacyOBDExchange.command(pid: 0xFF,
            observation: ELMProtocolObservation(reply: "3")))
    }

    func testEvidenceDoesNotSurviveReconnectOrProtocolChange() throws {
        let id = UUID()
        let observation = try ELMProtocolObservation(reply: "3")
        let evidence = StandardOBDSessionEvidence(sessionID: id, observation: observation)
        XCTAssertTrue(evidence.isCurrent(id, observation: observation))
        XCTAssertFalse(evidence.isCurrent(UUID(), observation: observation))
        XCTAssertFalse(evidence.isCurrent(id, observation: try ELMProtocolObservation(reply: "5")))
        XCTAssertNil(evidence.advancedCapabilities)
    }
}
