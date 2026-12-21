import Foundation
import XCTest
@testable import DiagnosticCore

final class STNProtocolInspectionTests: XCTestCase {
    func testDocumentedPresetAndSpeed() throws {
        let report = try XCTUnwrap(STNProtocolInspection.parse(preset: "STPR\r33", bitrate: "STPBRR\r500000"))
        XCTAssertEqual(report.preset, .hsCAN11_500)
        XCTAssertEqual(report.reportedBitrate, 500000)
        XCTAssertEqual(STNProtocolPreset.msCAN11_125.bitrate, 125000)
        XCTAssertNil(STNProtocolPreset.msCAN11_125.standardProtocol)
        XCTAssertNil(try STNProtocolInspection.parse(preset: "?", bitrate: "?"))
        XCTAssertThrowsError(try STNProtocolInspection.parse(preset: "33", bitrate: "500000\rERROR"))
    }
    func testOnlyReportedSTNFamiliesAreQueried() async throws {
        let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var commands: [String] = []
        let generic = try await STNProtocolInspection.run(initial: session, family: .vgate,
            sessionIsCurrent: { true }, invalidate: { XCTFail() }) { command in
                commands.append(command)
                return "?"
            }
        XCTAssertNil(generic)
        XCTAssertTrue(commands.isEmpty)
        let result = try await STNProtocolInspection.run(initial: session, family: .obdLink,
            sessionIsCurrent: { true }, invalidate: { XCTFail() }) { command in
                commands.append(command)
                return command == "STPR" ? "33" : "500000"
            }
        XCTAssertEqual(commands, ["STPR", "STPBRR"])
        XCTAssertEqual(result?.preset, .hsCAN11_500)
    }
    func testInconsistentPhysicalPresetNeverGrantsAccess() async throws {
        let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var invalidated = false
        do {
            _ = try await STNProtocolInspection.run(initial: session, family: .stn,
                sessionIsCurrent: { true }, invalidate: { invalidated = true }) { command in
                    command == "STPR" ? "53" : "125000"
                }
            XCTFail("expected mismatch")
        } catch { XCTAssertEqual(error as? STNProtocolInspection.Failure, .inconsistentPreset) }
        XCTAssertTrue(invalidated)
    }
}
