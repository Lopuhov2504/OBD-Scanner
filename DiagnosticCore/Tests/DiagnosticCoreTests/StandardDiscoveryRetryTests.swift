import Foundation
import XCTest
@testable import DiagnosticCore

final class StandardDiscoveryRetryTests: XCTestCase {
    func testExplicitNoDataRetriedOnce() async throws {
        let id = UUID()
        let evidence = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "6"))
        var count = 0
        let result = try await StandardECUDiscovery.run(initial: evidence, sessionID: id,
            sessionIsCurrent: { true }, send: { command in
                if command == "ATDPN" { return "6" }
                if command == "0100" {
                    count += 1
                    return count == 1 ? "NO DATA" : "7E8 06 41 00 80 00 00 00"
                }
                return "OK"
            }, invalidate: { XCTFail("Unexpected invalidation") })
        XCTAssertEqual(count, 2)
        XCTAssertEqual(result.responders.count, 1)
    }
}
