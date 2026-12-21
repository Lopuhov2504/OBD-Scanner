import XCTest
@testable import DiagnosticCore

final class AdapterCapabilityInspectionTests: XCTestCase {
    func testStandardFamiliesAndLegacyTransport() async throws {
        for (name, code) in [("ELM327 v1.5", "3"), ("Vgate vLinker", "5"), ("OBDLink MX+", "6")] {
            let initial = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: code))
            var commands: [String] = []
            let result = try await AdapterCapabilityInspection.run(initial: initial,
                sessionIsCurrent: { true }, invalidate: { XCTFail("unexpected invalidation") }) { command in
                commands.append(command)
                switch command {
                case "ATI": return name
                case "ATDPN": return code
                case "ATDP": return "AUTO, ISO OBD"
                default: return "410080000001"
                }
            }
            XCTAssertEqual(commands, ["ATI", "ATDPN", "ATDP", "0100", "ATDPN"])
            XCTAssertEqual(result.supportedPIDCount, 2)
            XCTAssertFalse(result.additionalNetworksVerified)
            XCTAssertNil(result.assessment.advancedCapabilities)
        }
    }
    func testChangedProtocolInvalidates() async throws {
        let initial = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
        var invalidated = false
        do {
            _ = try await AdapterCapabilityInspection.run(initial: initial, sessionIsCurrent: { true },
                invalidate: { invalidated = true }) { command in command == "ATI" ? "ELM327" : "8" }
            XCTFail("expected changed protocol")
        } catch { XCTAssertEqual(error as? AdapterCapabilityInspection.Failure, .protocolChanged) }
        XCTAssertTrue(invalidated)
    }
    func testUnsupportedProtocolDoesNotBecomeLegacy() throws {
        let initial = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "B"))
        let identity = try AdapterIdentityObservation(identityReply: "ELM327", protocolReply: "B")
        XCTAssertThrowsError(try StandardAdapterProbe(identity: identity, initial: initial,
            sessionID: initial.sessionID, supportedPIDReply: "410080000000"))
    }
}
