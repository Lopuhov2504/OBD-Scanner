import XCTest
@testable import DiagnosticCore

final class STNNetworkConfigurationTests: XCTestCase {
    private func profile() throws -> STNVerifiedBenchProfile {
        try .init(deviceIdentity: "fixture-device", firmwareIdentity: "fixture-fw",
                  networkID: "fixture-ms", preset: .msCAN11_125, evidence: "synthetic only")
    }
    func testVerifiedBenchSelectionAndReadback() async throws {
        let p = try profile()
        var revoked = false
        var commands: [String] = []
        let result = try await STNNetworkConfiguration.configure(profile: p,
            deviceIdentity: p.deviceIdentity, firmwareIdentity: p.firmwareIdentity,
            isolatedBench: true, sessionIsCurrent: { true },
            revokeStandardEvidence: { revoked = true }, invalidate: { XCTFail() }) { command in
                XCTAssertTrue(revoked)
                commands.append(command)
                if command == "STPR" { return "53" }
                if command == "STPBRR" { return "125000" }
                return "OK"
            }
        XCTAssertEqual(commands, ["STPC", "STP53", "STPR", "STPBRR"])
        XCTAssertEqual(result.reported.preset, .msCAN11_125)
        XCTAssertFalse(result.physicalCommunicationVerified)
    }
    func testNoCommandsWithoutExactBenchApproval() async throws {
        let p = try profile()
        for (candidate, bench, firmware) in [(nil as STNVerifiedBenchProfile?, true, p.firmwareIdentity),
                                             (p, false, p.firmwareIdentity), (p, true, "different")] {
            do {
                _ = try await STNNetworkConfiguration.configure(profile: candidate,
                    deviceIdentity: p.deviceIdentity, firmwareIdentity: firmware,
                    isolatedBench: bench, sessionIsCurrent: { true },
                    revokeStandardEvidence: { XCTFail() }, invalidate: { XCTFail() }) { _ in
                        XCTFail("unexpected traffic")
                        return "OK"
                    }
                XCTFail("expected refusal")
            } catch {}
        }
    }
    func testWrongReadbackInvalidates() async throws {
        let p = try profile()
        var invalidated = false
        do {
            _ = try await STNNetworkConfiguration.configure(profile: p,
                deviceIdentity: p.deviceIdentity, firmwareIdentity: p.firmwareIdentity,
                isolatedBench: true, sessionIsCurrent: { true },
                revokeStandardEvidence: {}, invalidate: { invalidated = true }) { command in
                    if command == "STPR" { return "33" }
                    if command == "STPBRR" { return "500000" }
                    return "OK"
                }
            XCTFail("expected mismatch")
        } catch { XCTAssertEqual(error as? STNNetworkConfiguration.Failure, .readbackMismatch) }
        XCTAssertTrue(invalidated)
    }
}
