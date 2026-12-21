import Foundation
import XCTest
@testable import DiagnosticCore

final class Stage4DiscoveryIntegrationTests: XCTestCase {
    func testStandardReportHistoryAndNoFactoryInference() throws {
        let report = try StandardECUDiscovery.parseCAN(
            "7E8 06 41 00 80 00 00 00\r7E9 06 41 00 40 00 00 00",
            observation: ELMProtocolObservation(reply: "6"))
        var history = try ECUDiscoveryHistory()
        try history.append(report: report, scope: nil, capturedAt: Date(timeIntervalSince1970: 100))
        let restored = try ECUDiscoveryHistory(data: history.encoded())
        let historical = try XCTUnwrap(restored.entries.first?.report)
        XCTAssertEqual(historical, report)
        XCTAssertEqual(ECUDiscoveryReporting.correlate(report: historical, scope: nil, catalog: .production).count, 2)
        XCTAssertTrue(ECUDiscoveryReporting.correlate(report: historical, scope: nil, catalog: .production).allSatisfy { $0.referenceIDs.isEmpty })
        let text = ECUDiscoveryReporting.text(report: historical, scope: nil, catalog: .production)
        XCTAssertTrue(text.contains("7E8"))
        XCTAssertTrue(text.contains("7E9"))
        XCTAssertTrue(text.contains("не подтверждены"))
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
        XCTAssertTrue(ECUNetworkInventory.production.entries.isEmpty)
    }
}
