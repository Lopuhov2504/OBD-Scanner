import Foundation
import XCTest
@testable import DiagnosticCore

final class AdapterStabilityCheckTests: XCTestCase {
    func testTenRequestsAndMeasuredLatency() async throws {
        let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var tick: Double = 0
        var commands: [String] = []
        var pauses = 0
        let result = try await AdapterStabilityCheck.run(initial: session,
            sessionIsCurrent: { true }, now: { tick }, pause: { pauses += 1 },
            invalidate: { XCTFail("unexpected invalidation") }) { command in
                commands.append(command)
                tick += 0.125
                return command == "ATDPN" ? "6" : "410080000000"
            }
        XCTAssertEqual(result.completed, 10)
        XCTAssertEqual(result.averageMilliseconds, 125)
        XCTAssertEqual(result.maximumMilliseconds, 125)
        XCTAssertNil(result.failure)
        XCTAssertEqual(pauses, 9)
        XCTAssertEqual(commands, ["ATDPN"] + Array(repeating: "0100", count: 10) + ["ATDPN"])
    }
    func testExtendedRunAndPeriodicProtocolChecks() async throws {
        let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var requests = 0
        var checks = 0
        var pauses = 0
        let result = try await AdapterStabilityCheck.run(initial: session, count: 300,
            sessionIsCurrent: { true }, now: { 0 }, pause: { pauses += 1 },
            invalidate: { XCTFail("unexpected invalidation") }) { command in
                if command == "ATDPN" { checks += 1; return "6" }
                requests += 1
                return "410080000000"
            }
        XCTAssertEqual(requests, 300)
        XCTAssertEqual(checks, 11)
        XCTAssertEqual(pauses, 299)
        XCTAssertTrue(result.passed)
    }
    func testProtocolDriftDuringExtendedRunStopsTraffic() async throws {
        let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var requests = 0
        var checks = 0
        var invalidated = false
        let result = try await AdapterStabilityCheck.run(initial: session, count: 300,
            sessionIsCurrent: { !invalidated }, now: { 0 }, pause: {},
            invalidate: { invalidated = true }) { command in
                if command == "ATDPN" { checks += 1; return checks == 1 ? "6" : "8" }
                requests += 1
                return "410080000000"
            }
        XCTAssertEqual(requests, 30)
        XCTAssertTrue(invalidated)
        XCTAssertFalse(result.passed)
    }
    func testNoReplayAfterMalformedReply() async throws {
        let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "5"))
        var requests = 0
        let result = try await AdapterStabilityCheck.run(initial: session, count: 5,
            sessionIsCurrent: { true }, now: { 0 }, pause: {},
            invalidate: { XCTFail("unexpected invalidation") }) { command in
                if command == "ATDPN" { return "5" }
                requests += 1
                return requests == 1 ? "410080000000" : "NO DATA"
            }
        XCTAssertEqual(requests, 2)
        XCTAssertEqual(result.completed, 1)
        XCTAssertNotNil(result.failure)
    }
}
