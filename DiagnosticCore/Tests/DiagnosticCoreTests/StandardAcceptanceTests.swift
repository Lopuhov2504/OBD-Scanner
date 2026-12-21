import Foundation
import XCTest
@testable import DiagnosticCore

final class StandardAcceptanceTests: XCTestCase {
    func testEveryStandardProtocolManualAndAutomatic() async throws {
        for code in 1...9 {
            for prefix in ["", "A"] {
                let protocolReply = prefix + String(code)
                let session = UUID()
                let observation = try ELMProtocolObservation(reply: protocolReply)
                let initial = StandardOBDSessionEvidence(sessionID: session, observation: observation)
                let identity = try AdapterIdentityObservation(identityReply: "ELM327 v1.5", protocolReply: protocolReply)
                let probe = try StandardAdapterProbe(identity: identity, initial: initial,
                    sessionID: session, supportedPIDReply: "410080000001")
                XCTAssertNil(probe.advancedCapabilities)
                var clock = 0.0
                let stability = try await AdapterStabilityCheck.run(initial: initial, count: 2,
                    sessionIsCurrent: { true }, now: { clock += 0.01; return clock },
                    pause: {}, invalidate: { XCTFail() }, send: { cmd in
                        XCTAssertTrue(["ATDPN", "0100"].contains(cmd))
                        return cmd == "ATDPN" ? protocolReply : "410080000001"
                    })
                XCTAssertTrue(stability.passed)
                let header = [6,8].contains(code) ? "7E8" : "18DAF110"
                var sent = [String]()
                let report = try await StandardECUDiscovery.run(initial: initial, sessionID: session,
                    sessionIsCurrent: { true }, send: { cmd in
                        sent.append(cmd)
                        if cmd == "ATDPN" { return protocolReply }
                        if cmd == "0100" { return code < 6 ? "410080000001\r410040000001" : header + " 06 41 00 80 00 00 01" }
                        return "OK"
                    }, invalidate: { XCTFail() })
                if code < 6 {
                    XCTAssertEqual(sent, ["ATDPN","0100","ATDPN"])
                    XCTAssertEqual(report.headerlessReplyCount, 2)
                    XCTAssertTrue(report.responders.isEmpty)
                } else {
                    XCTAssertEqual(sent, ["ATDPN","ATS1","ATH1","0100","ATH0","ATS0","ATDPN"])
                    XCTAssertEqual(report.responders.first?.supportedPIDs, [1,32])
                    XCTAssertEqual(report.responders.first?.address, header)
                }
                let scan = try ProfessionalScan(report: report, scope: nil, capturedAt: Date(timeIntervalSince1970: 123),
                    started: session, current: session, protocolCode: String(code), inspected: session, stability: stability)
                var history = try ECUDiscoveryHistory()
                try scan.save(in: &history)
                try scan.save(in: &history)
                let bytes = try history.encoded()
                XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains(session.uuidString))
                let saved = try ECUDiscoveryHistory(data: bytes)
                XCTAssertEqual(saved.entries.count, 1)
                XCTAssertEqual(saved.entries.first?.report, report)
                XCTAssertEqual(saved.entries.first?.evidence?.passed, true)
                XCTAssertEqual(saved.entries.first?.evidence?.completed, 2)
            }
        }
    }

    func testInvalidProtocolReadbackEndsSessionBeforeProbe() async throws {
        let session = UUID()
        let initial = StandardOBDSessionEvidence(sessionID: session, observation: try ELMProtocolObservation(reply: "6"))
        var invalidated = 0
        do {
            _ = try await AdapterStabilityCheck.run(initial: initial, count: 1,
                sessionIsCurrent: { true }, now: { 0 }, pause: {}, invalidate: { invalidated += 1 },
                send: { XCTAssertEqual($0, "ATDPN"); return "6\r7" })
            XCTFail()
        } catch { XCTAssertEqual(invalidated, 1) }
        do {
            _ = try await StandardECUDiscovery.run(initial: initial, sessionID: session,
                sessionIsCurrent: { true }, send: { XCTAssertEqual($0, "ATDPN"); return "?" },
                invalidate: { invalidated += 1 })
            XCTFail()
        } catch { XCTAssertEqual(invalidated, 2) }
    }

    func testAllOfflineModelsAndBrandAliases() throws {
        for entry in ReferenceVehicleIndex.entries {
            let defaultMake = try XCTUnwrap(OnlineVehicleCatalog.makes(for: entry.brand).first)
            let make = entry.model.hasPrefix("RAM ") ? "RAM" : defaultMake
            let row = ["Make":make, "Model":entry.model, "ModelYear":"2020"]
            let data = try JSONSerialization.data(withJSONObject: ["Results":[row]])
            let mapped = try VINCatalogLookup.decode(data)
            XCTAssertEqual(mapped.brand, entry.brand)
            XCTAssertEqual(mapped.model, entry.model)
        }
    }

    func testVINResponseIdentityAndErrors() throws {
        let vin = "1C4RJFAG0EC123456"
        func decode(_ echoed: String, _ code: String) throws -> VINVehicleSuggestion {
            let row = ["Make":"Jeep", "Model":"Grand Cherokee", "ModelYear":"2014", "VIN":echoed, "ErrorCode":code]
            return try VINCatalogLookup.decode(JSONSerialization.data(withJSONObject: ["Results":[row]]), requestedVIN: vin)
        }
        XCTAssertEqual(try decode(vin, "0").modelYear, 2014)
        XCTAssertThrowsError(try decode(vin, "0,14"))
        XCTAssertThrowsError(try decode("1C4RJFAG0EC123457", "0"))
        XCTAssertThrowsError(try decode("", "0"))
    }

    func testRAMDuplicateAfterNormalization() throws {
        let data = Data(#"{"Results":[{"Make_Name":"RAM","Model_Name":"1500"},{"Make_Name":"RAM","Model_Name":"RAM 1500"}]}"#.utf8)
        XCTAssertEqual(try OnlineVehicleCatalog.decode(data, make: "RAM", year: 2020).count, 1)
    }

    private func archivedScan(_ evidence: [String: Any]? = nil) throws -> Data {
        var entry: [String: Any] = [
            "id": "00000000-0000-0000-0000-000000000001",
            "capturedAt": 120.0,
            "report": ["protocolCode": "4", "responders": [], "headerlessReplyCount": 2] as [String: Any]
        ]
        if let evidence { entry["evidence"] = evidence }
        return try JSONSerialization.data(withJSONObject: ["version": 1, "entries": [entry]] as [String: Any])
    }

    func testPreUpgradeArchivePreservesOriginalScan() throws {
        let baseline = try ECUDiscoveryHistory(data: archivedScan())
        let old = try XCTUnwrap(baseline.entries.first)
        XCTAssertNil(old.evidence)
        XCTAssertEqual(old.report.headerlessReplyCount, 2)
        XCTAssertEqual(old.capturedAt, Date(timeIntervalSinceReferenceDate: 120))
        let restored = try ECUDiscoveryHistory(data: baseline.encoded())
        XCTAssertEqual(restored.entries, baseline.entries)
    }

    func testRejectsCorruptArchivedMeasurements() throws {
        let valid: [String: Any] = ["inspected":true, "requested":10, "completed":10, "passed":true, "mean":12.5]
        let accepted = try ECUDiscoveryHistory(data: archivedScan(valid))
        XCTAssertEqual(accepted.entries.first?.evidence?.passed, true)
        let changes: [[String:Any]] = [["requested":0], ["requested":301], ["completed":9],
            ["completed":11], ["mean":-1.0], ["requested":NSNull()], ["mean":NSNull()]]
        for change in changes {
            let invalid = valid.merging(change) { _, value in value }
            let bytes = try archivedScan(invalid)
            XCTAssertThrowsError(try ECUDiscoveryHistory(data: bytes))
        }
    }
}
