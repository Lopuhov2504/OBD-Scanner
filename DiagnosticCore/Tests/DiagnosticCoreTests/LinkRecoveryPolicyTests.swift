import XCTest
@testable import DiagnosticCore

final class LinkRecoveryPolicyTests: XCTestCase {
    func testOnlyOptedInIdleEstablishedLinkMayRecover() {
        for mask in 0..<32 {
            let actual = LinkRecoveryPolicy.permits(optedIn: mask & 1 != 0,
                connected: mask & 2 != 0, busy: mask & 4 != 0,
                commandPending: mask & 8 != 0, liveRunning: mask & 16 != 0)
            XCTAssertEqual(actual, mask == 3)
        }
    }
}
