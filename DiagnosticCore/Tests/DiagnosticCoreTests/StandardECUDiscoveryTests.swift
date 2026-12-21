import Foundation
import XCTest
@testable import DiagnosticCore

final class StandardECUDiscoveryTests: XCTestCase {
    func testCAN11BitDeduplicatesAndReadsBitmap() throws {
        let report = try StandardECUDiscovery.parseCAN(
            "0100\r7E8 06 41 00 80 00 00 01 00\r7E9 06 41 00 40 00 00 00\r7E8 06 41 00 80 00 00 01",
            observation: ELMProtocolObservation(reply: "A6"))
        XCTAssertEqual(report.responders.map(\.address), ["7E8", "7E9"])
        XCTAssertEqual(report.responders[0].supportedPIDs, [1, 32])
        XCTAssertEqual(report.responders[1].supportedPIDs, [2])
        XCTAssertNil(report.headerlessReplyCount)
    }

    func testCAN29BitFormats() throws {
        let report = try StandardECUDiscovery.parseCAN(
            "18DAF110 06 41 00 80 00 00 00\r18 DA F1 11 06 41 00 40 00 00 00",
            observation: ELMProtocolObservation(reply: "7"))
        XCTAssertEqual(report.responders.map(\.address), ["18DAF110", "18DAF111"])
    }

    func testRejectsWrongServiceWidthAndConflictingData() throws {
        let observation = try ELMProtocolObservation(reply: "6")
        for raw in ["NO DATA", "410080000000", "7E8 06 42 00 80 00 00 00",
            "18DAF110 06 41 00 80 00 00 00", "123 06 41 00 80 00 00 00",
            "7E8 06 41 00 80 00 00", "7E8 06 41 00 80 00 00 00\r7E8 06 41 00 40 00 00 00"] {
            XCTAssertThrowsError(try StandardECUDiscovery.parseCAN(raw, observation: observation))
        }
    }

    func testCANProbeRestoresSettings() async throws {
        let id = UUID()
        let initial = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "6"))
        var commands: [String] = []
        let report = try await StandardECUDiscovery.run(initial: initial, sessionID: id,
            sessionIsCurrent: { true }, send: { cmd in
                commands.append(cmd)
                if cmd == "ATDPN" { return "6" }
                if cmd == "0100" { return "7E8 06 41 00 80 00 00 00" }
                return "OK"
            }, invalidate: { XCTFail("Unexpected invalidation") })
        XCTAssertEqual(commands, ["ATDPN","ATS1","ATH1","0100","ATH0","ATS0","ATDPN"])
        XCTAssertEqual(report.responders.count, 1)
    }

    func testRestoreFailureInvalidatesSession() async throws {
        let id = UUID()
        let initial = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "6"))
        var invalidated = false
        do {
            _ = try await StandardECUDiscovery.run(initial: initial, sessionID: id,
                sessionIsCurrent: { true }, send: { cmd in
                    switch cmd {
                    case "ATDPN": return "6"
                    case "0100": return "7E8 06 41 00 80 00 00 00"
                    case "ATH0": return "?"
                    default: return "OK"
                    }
                }, invalidate: { invalidated = true })
            XCTFail("Restore failure accepted")
        } catch { XCTAssertTrue(invalidated) }
    }

    func testLegacyDoesNotInventAddresses() async throws {
        let id = UUID()
        let initial = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "4"))
        var commands: [String] = []
        let report = try await StandardECUDiscovery.run(initial: initial, sessionID: id,
            sessionIsCurrent: { true }, send: { cmd in
                commands.append(cmd)
                return cmd == "ATDPN" ? "4" : "410080000000\r410040000000"
            }, invalidate: { XCTFail("Unexpected invalidation") })
        XCTAssertEqual(commands, ["ATDPN","0100","ATDPN"])
        XCTAssertEqual(report.headerlessReplyCount, 2)
        XCTAssertTrue(report.responders.isEmpty)
    }

    func testLegacyDriftAndUnreadableFinalProtocolDiscardScan() async throws {
        for end in ["5", "?", "NO DATA"] {
            let id = UUID()
            let initial = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "4"))
            var invalidated = false
            var commands = [String]()
            do {
                _ = try await StandardECUDiscovery.run(initial: initial, sessionID: id,
                    sessionIsCurrent: { true }, send: { command in
                        commands.append(command)
                        if command == "0100" { return "410080000000" }
                        return commands.count == 1 ? "4" : end
                    }, invalidate: { invalidated = true })
                XCTFail("Unverified final protocol")
            } catch {
                XCTAssertTrue(invalidated)
                XCTAssertEqual(commands, ["ATDPN","0100","ATDPN"])
            }
        }
    }

    func testReplacementSessionNeverInvalidated() async throws {
        let id = UUID()
        let initial = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "6"))
        var current = true
        do {
            _ = try await StandardECUDiscovery.run(initial: initial, sessionID: id,
                sessionIsCurrent: { current }, send: { cmd in
                    if cmd == "ATS1" { current = false }
                    return cmd == "ATDPN" ? "6" : "OK"
                }, invalidate: { XCTFail("Replacement must not be invalidated") })
            XCTFail("Stale session accepted")
        } catch { XCTAssertFalse(current) }
    }
}
