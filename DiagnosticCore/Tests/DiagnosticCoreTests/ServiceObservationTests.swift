import Foundation
import XCTest
@testable import DiagnosticCore

final class ServiceObservationTests: XCTestCase {
    func read(_ id: UUID, _ code: String, overrides: [String:String] = [:]) async throws -> ServiceObservation {
        let initial = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: code))
        let replies = ["ATDPN":code, "0100":"410088198001", "0120":"412000000001", "0140":"414040000000",
                       "0101":"410180000000", "0105":"41055A", "010C":"410C0FA0", "010D":"410D00",
                       "0111":"4111FF", "0142":"414230D4"]
        return try await ServiceObservation.capture(initial: initial, current: { true }, invalidate: { XCTFail() },
            send: { command in
                guard let response = overrides[command] ?? replies[command] else {
                    XCTFail("Unlisted request"); throw ServiceObservation.Failure.unsupported
                }
                return response
            })
    }

    func testReadStandardMeasurementsOnAllSelectedProtocols() async throws {
        for code in 1...9 {
            let item = try await read(UUID(), String(code))
            XCTAssertEqual(item.values, [1:1,5:50,12:1000,13:0,17:100,66:12.5])
            XCTAssertTrue(item.unavailable.isEmpty)
        }
    }

    func testConflictingAndMissingValuesNeverBecomeZero() async throws {
        let item = try await read(UUID(), "6", overrides: ["010D":"NO DATA","0105":"41055A\r41056A"])
        XCTAssertNil(item.values[5])
        XCTAssertNil(item.values[13])
        XCTAssertEqual(item.unavailable,[5,13])
    }

    func testNoUnsupportedPolling() async throws {
        let id = UUID()
        let initial = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "6"))
        var log = [String]()
        let item = try await ServiceObservation.capture(initial: initial, current: { true }, invalidate: { XCTFail() },
            send: { cmd in
                log.append(cmd)
                return ["ATDPN":"6","0100":"410008000000","0105":"410528"][cmd] ?? "?"
            })
        XCTAssertEqual(log,["ATDPN","0100","0105","ATDPN"])
        XCTAssertEqual(item.values,[5:0])
    }

    func testCrossSessionAndProtocolComparisonRejected() async throws {
        let id = UUID()
        let first = try await read(id,"6")
        let same = try await read(id,"6")
        let other = try await read(UUID(),"6")
        let changed = try await read(id,"7")
        XCTAssertTrue(try same.text(previous: first).contains("→"))
        XCTAssertThrowsError(try other.text(previous: first))
        XCTAssertThrowsError(try changed.text(previous: first))
    }

    func testDriftInvalidatesAndDiscards() async throws {
        let initial = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var checks = 0
        var invalidated = false
        do {
            _ = try await ServiceObservation.capture(initial: initial, current: { true }, invalidate: { invalidated = true },
                send: { cmd in
                    if cmd == "ATDPN" { checks += 1; return checks == 1 ? "6" : "7" }
                    return cmd == "0100" ? "410008000000" : "41055A"
                })
            XCTFail()
        } catch { XCTAssertTrue(invalidated) }
    }

    func testOnlyCommonPIDsWhenRespondersDisagree() async throws {
        let initial = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var log = [String]()
        let item = try await ServiceObservation.capture(initial: initial, current: { true }, invalidate: { XCTFail() },
            send: { cmd in
                log.append(cmd)
                return ["ATDPN":"6","0100":"410088180001\r410008008000","0105":"41055A\r41055A"][cmd] ?? "?"
            })
        XCTAssertEqual(log, ["ATDPN","0100","0105","ATDPN"])
        XCTAssertTrue(item.restrictedToCommonSupport)
        XCTAssertEqual(item.values, [5:50])
        XCTAssertTrue(try item.text().contains("общими параметрами"))
    }

    func testDisjointMasksCannotProduceMeasurements() async throws {
        do {
            _ = try await read(UUID(), "6", overrides: ["0100":"410008000000\r410080000000"])
            XCTFail("No shared PID")
        } catch ServiceObservation.Failure.missing {}
    }

    func testPayloadDiffIsLocalAndBounded() throws {
        let diff = try ConfigurationDifference(before:"01 aa\n03", after:"01FF04")
        XCTAssertEqual(diff.changed,[1,2])
        XCTAssertFalse(diff.text.contains("FF"))
        XCTAssertTrue(try ConfigurationDifference(before:"AA", after:"aa").changed.isEmpty)
        for invalid in ["","A","A0B1","0x","zz",String(repeating:"0",count:8194)] {
            XCTAssertThrowsError(try ConfigurationDifference(before:"00",after:invalid))
        }
    }
}
