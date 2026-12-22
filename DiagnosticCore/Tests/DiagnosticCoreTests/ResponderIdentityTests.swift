import XCTest
@testable import DiagnosticCore

final class ResponderIdentityTests: XCTestCase {
    private let session = UUID()

    private func scan(_ values: [String:String], code: String = "6", id: UUID? = nil,
                      identity: Bool = true) async throws -> ResponderDiagnostics {
        let start = StandardOBDSessionEvidence(sessionID: id ?? session,
            observation: try ELMProtocolObservation(reply: code))
        var sent: [String] = []
        let result = try await ResponderDiagnostics.capture(initial: start, includeIdentity: identity,
            current: { true }, invalidate: { XCTFail("Unexpected disconnect") }) { cmd in
                XCTAssertTrue(ReleaseChecks.permits(cmd))
                sent.append(cmd)
                if cmd == "ATDPN" { return code }
                if cmd.hasPrefix("AT") { return "OK" }
                return values[cmd] ?? "NO DATA"
            }
        let extra = identity ? ["0904","0906","090A"] : []
        XCTAssertEqual(sent, ["ATDPN","ATS1","ATH1","0101","03","07","0A"] + extra + ["ATH0","ATS0","ATDPN"])
        return result
    }

    func testInterleavedCalibrationAndCVN() async throws {
        let frames = [
            "7E8 10 13 49 04 01 41 42 43", "7E9 10 13 49 04 01 58 59 5A",
            "7E9 21 00 00 00 00 00 00 00", "7E8 21 00 00 00 00 00 00 00",
            "7E8 22 00 00 00 00 00 00 00", "7E9 22 00 00 00 00 00 00 00"
        ].joined(separator: "\r")
        let s = try await scan(["0904":frames,"0906":"7E9 07 49 06 01 00 0A A0 FF",
                                "03":"7E8 04 43 01 03 00"])
        XCTAssertEqual(s.rows.map(\.id), ["7E8","7E9"])
        XCTAssertEqual(s.rows[0].codes[3], ["P0300"])
        XCTAssertEqual(s.rows[0].identification[4], ["ABC"])
        XCTAssertNil(s.rows[0].identification[6])
        XCTAssertEqual(s.rows[1].identification[4], ["XYZ"])
        XCTAssertEqual(s.rows[1].identification[6], ["000AA0FF"])
        XCTAssertTrue(s.rows[1].codes.isEmpty)
        XCTAssertFalse(s.report.contains(session.uuidString))
    }

    func testECUName29Bit() async throws {
        let raw = ["18 DA F1 10 10 17 49 0A 01 45 43 55", "18DAF110 21 31 00 00 00 00 00 00",
                   "18DAF110 22 00 00 00 00 00 00 00", "18DAF110 23 00 00 00 AA AA AA AA"]
        // 0x17 payload bytes: 6 + 7 + 7 + 3. Only the last four AA bytes are padding.
        var corrupted = raw
        corrupted[3] = "18DAF110 23 00 00 AA AA AA AA AA"
        let partial = try await scan(["090A":corrupted.joined(separator: "\r"), "03":"18DAF110 02 43 00"], code:"9")
        XCTAssertEqual(partial.rejected,["090A"])
        XCTAssertNil(partial.rows.first?.identification[10])
        XCTAssertEqual(partial.rows.first?.codes[3],[])
        let s = try await scan(["090A": raw.joined(separator: "\r")], code:"9")
        let row = try XCTUnwrap(s.rows.first)
        XCTAssertEqual(row.id,"18DAF110")
        XCTAssertEqual(row.identification[10],["ECU1"])
        XCTAssertNil(row.codes[10])
        XCTAssertNil(row.status)
    }

    func testInvalidPIDDiscardsOnlyThatGroup() async throws {
        let s = try await scan(["03":"7E8 02 43 00", "0904":"7E8 10 13 49 04 01 41 42 43",
            "0906":"7E8 07 49 06 01 12 34 56 78\r7E9 07 49 06 02 00 00 00 00",
            "090A":"7E8 07 49 06 01 00 00 00 01"])
        XCTAssertEqual(s.rejected,["0904","0906","090A"])
        XCTAssertEqual(s.rows.first?.codes[3],[])
        XCTAssertTrue(try XCTUnwrap(s.rows.first).identification.isEmpty)
    }

    func testIdentityOffByDefaultDoesNotLabelMissing() async throws {
        let s = try await scan(["03":"7E8 02 43 00"], identity:false)
        XCTAssertFalse(s.report.contains("CVN"))
        XCTAssertFalse(s.report.contains("CAL ID"))
    }

    func testAddressChangesAreLocal() async throws {
        let a = try await scan(["0101":"7E8 06 41 01 81 00 00 00","03":"7E8 04 43 01 03 00\r7E9 04 43 01 01 01",
                                "0906":"7E8 07 49 06 01 12 34 56 78"])
        try await Task.sleep(nanoseconds: 2_000_000)
        let b = try await scan(["0101":"7E8 06 41 01 01 00 00 00","03":"7E8 04 43 01 04 20\r7EA 02 43 00",
                                "0906":"7E8 07 49 06 01 12 34 56 79"])
        let diff = try b.changes(since:a)
        XCTAssertTrue(diff.contains("появились P0420"))
        XCTAssertTrue(diff.contains("не повторились P0300"))
        XCTAssertTrue(diff.contains("CVN · значения отличаются"))
        XCTAssertTrue(diff.contains("7E9\nВ повторном опросе нет"))
        XCTAssertTrue(diff.contains("7EA\nОтветил только"))
        XCTAssertFalse(diff.contains("P0101"))
        XCTAssertThrowsError(try a.changes(since:b))
    }

    func testCrossSessionAndProtocolComparisonRejected() async throws {
        let a = try await scan(["03":"7E8 02 43 00"])
        let b = try await scan(["03":"7E8 02 43 00"],id:UUID())
        let c = try await scan(["03":"7E8 02 43 00"],code:"8")
        XCTAssertThrowsError(try b.changes(since:a))
        XCTAssertThrowsError(try c.changes(since:a))
        XCTAssertThrowsError(try a.changes(since:a))
    }

    func testCountMismatchDoesNotSuggestRepair() async throws {
        let a = try await scan(["0101":"7E8 06 41 01 81 00 00 00","03":"7E8 04 43 01 03 01"])
        try await Task.sleep(nanoseconds: 2_000_000)
        let b = try await scan(["0101":"7E8 06 41 01 81 00 00 00","03":"7E8 02 43 00"])
        let diff = try b.changes(since:a)
        XCTAssertTrue(diff.contains("Сохранённые · недостаточно данных"))
        XCTAssertFalse(diff.contains("не повторились"))
    }

    func testNewReferencesHaveNoFactoryPermissions() {
        let power = ReferencePowertrainIndex.examples(brand:"Abarth",model:"595",generation:"Серия 2016",year:nil)
        XCTAssertEqual(power.count,6)
        XCTAssertTrue(power.allSatisfy { $0.modelYear == nil })
        XCTAssertEqual(ReferencePowertrainIndex.examples(brand:"Jeep",model:"Compass",generation:"MK",year:2016).count,3)
        XCTAssertTrue(ReferencePowertrainIndex.examples(brand:"Jeep",model:"Compass",generation:"MK",year:2017).isEmpty)
        XCTAssertEqual(DocumentedECUIndex.references(brand:"Dodge / RAM",model:"Journey",year:2014,family:.engine).first?.name,"PCM")
        XCTAssertTrue(VerifiedECURouteCatalog.empty.routes.isEmpty)
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
    }
}
