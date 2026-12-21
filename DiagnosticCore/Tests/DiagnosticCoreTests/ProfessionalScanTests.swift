import Foundation
import XCTest
@testable import DiagnosticCore

final class ProfessionalScanTests: XCTestCase {
    let session = UUID()
    let date = Date(timeIntervalSince1970: 123456)
    let jeep = VehicleDiagnosticScope(brand: "Jeep", model: "Grand Cherokee", generation: "WK2",
                                      modelYear: 2014, engine: "3.6 Pentastar V6")
    func scan(_ id: UUID?, code: String = "6", scope: VehicleDiagnosticScope? = nil,
              prior: UUID? = nil, probe: String = "6", failed: Bool = false) throws -> ProfessionalScan {
        let observation = try ELMProtocolObservation(reply: "6")
        let report = try StandardECUDiscovery.parseCAN("7E8 06 41 00 80 00 00 00", observation: observation)
        let timing = AdapterStabilityCheck.Report(sessionID: prior ?? session,
            protocolValue: try ELMProtocolObservation(reply: probe).selectedProtocol,
            requested: 1, replyMilliseconds: [12], failure: failed ? "private detail" : nil)
        return try ProfessionalScan(report: report, scope: scope, capturedAt: date,
            started: session, current: id, protocolCode: code, inspected: prior ?? session, stability: timing)
    }

    func testSessionAndProtocolChangesRejectScan() {
        XCTAssertThrowsError(try scan(nil))
        XCTAssertThrowsError(try scan(UUID()))
        XCTAssertThrowsError(try scan(session, code: "7"))
    }

    func testStaleMeasurementsExcluded() throws {
        let old = try scan(session, prior: UUID())
        XCTAssertFalse(old.inspectionCompleted)
        XCTAssertNil(old.stability)
        XCTAssertNil(try scan(session, probe: "7").stability)
        XCTAssertTrue(try scan(session).stability?.passed == true)
        let failed = try scan(session, failed: true)
        XCTAssertTrue(failed.summary.contains("не пройдено"))
        XCTAssertFalse(failed.summary.contains("private detail"))
        XCTAssertFalse(failed.summary.contains(session.uuidString))
    }

    func testProfileAndTimestampSurviveSaving() throws {
        let captured = try scan(session, scope: jeep)
        XCTAssertTrue(captured.catalogStatus.contains("двигатель для этого года: есть"))
        var history = try ECUDiscoveryHistory()
        try captured.save(in: &history)
        let restored = try ECUDiscoveryHistory(data: history.encoded())
        XCTAssertEqual(restored.entries.first?.scope, jeep)
        XCTAssertEqual(restored.entries.first?.capturedAt, date)
        XCTAssertNil(try scan(session).scope)
    }

    func testNoGuessForWrongYearOrBlankEngine() throws {
        let variant = VehicleDiagnosticScope(brand: jeep.brand, model: jeep.model, generation: jeep.generation,
                                             modelYear: 1998, engine: jeep.engine)
        XCTAssertTrue(try scan(session, scope: variant).catalogStatus.contains("поколение и год: нет"))
        let invalid = VehicleDiagnosticScope(brand: jeep.brand, model: jeep.model, generation: jeep.generation,
                                             modelYear: 2014, engine: " ")
        XCTAssertThrowsError(try scan(session, scope: invalid))
    }
}
