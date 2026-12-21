import Foundation
import XCTest
@testable import DiagnosticCore

final class ECUDiscoveryHistoryTests: XCTestCase {
    func testRoundTripAndLimit() throws {
        let report = try StandardECUDiscovery.parseCAN("7E8 06 41 00 80 00 00 00",
            observation: ELMProtocolObservation(reply: "6"))
        var history = try ECUDiscoveryHistory()
        for index in 0..<25 {
            try history.append(report: report, scope: nil, capturedAt: Date(timeIntervalSince1970: Double(index)))
        }
        let restored = try ECUDiscoveryHistory(data: history.encoded())
        XCTAssertEqual(restored.entries, history.entries)
        XCTAssertEqual(restored.entries.count, 20)
        XCTAssertEqual(restored.entries.first?.capturedAt.timeIntervalSince1970, 5)
    }
    func testInvalidHistoryRejected() throws {
        XCTAssertThrowsError(try ECUDiscoveryHistory(data: Data("{}".utf8)))
        XCTAssertThrowsError(try ECUDiscoveryHistory(data: Data("{\"version\":2,\"entries\":[]}".utf8)))
    }
}
