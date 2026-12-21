import Foundation
import XCTest
@testable import DiagnosticCore

final class StandardDiscoveryBoundedRetryTests: XCTestCase {
    func testOnlyExplicitNoData() {
        XCTAssertTrue(StandardECUDiscovery.isExplicitNoData("0100\rNO DATA"))
        XCTAssertTrue(StandardECUDiscovery.isExplicitNoData("NO DATA\r"))
        XCTAssertFalse(StandardECUDiscovery.isExplicitNoData("NO DATA\r7E8 06 41 00 80 00 00 00"))
        XCTAssertFalse(StandardECUDiscovery.isExplicitNoData("STOPPED"))
    }

    func testTwoNoDataRepliesNeverTriggerThirdRequest() async throws {
        let id = UUID()
        let evidence = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "6"))
        var count = 0
        var invalidated = false
        var phases: [StandardECUDiscoveryProgress] = []
        do {
            _ = try await StandardECUDiscovery.run(initial: evidence, sessionID: id,
                sessionIsCurrent: { true }, send: { command in
                    if command == "ATDPN" { return "6" }
                    if command == "0100" { count += 1; return "NO DATA" }
                    return "OK"
                }, invalidate: { invalidated = true }, progress: { phases.append($0) })
            XCTFail("No response accepted")
        } catch {
            XCTAssertEqual(count, 2)
            XCTAssertTrue(invalidated)
            XCTAssertEqual(phases.map(\.rawValue), ["checkingProtocol","configuring","reading","retrying","restoring","validating"])
        }
    }
}
