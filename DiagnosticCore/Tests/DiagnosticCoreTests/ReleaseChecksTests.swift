import XCTest
@testable import DiagnosticCore

final class ReleaseChecksTests: XCTestCase {
    func testReadCommands() {
        for cmd in ["ATZ","ATH1","ATS1","ATDPN","ATSP0","ATCRA","ATCRA7E8","ATSH7DF","STPBRR",
                    "0100","010C","020C00","03","07","0A","0902","090A","22F187","3E00"] +
                    StandardProtocolSelection.allCases.flatMap({ $0.configurationCommands }) {
            XCTAssertTrue(ReleaseChecks.permits(cmd), cmd)
        }
    }

    func testNoProfileCanGrantWriteAccess() {
        for cmd in ["2EF18701","3101FFFF","1003","1101","2701","ATSH7DF\r04","ATCRA7E8\n","ATSH800",
                    "ATSH-01","ATZ\r","ATTPA","0100\n","04 ","","22FF","ATCAF0","04\rATZ"] {
            XCTAssertFalse(ReleaseChecks.permits(cmd, confirmedClear: true), cmd)
        }
        XCTAssertFalse(ReleaseChecks.permits("04"))
        XCTAssertTrue(ReleaseChecks.permits("04", confirmedClear: true))
    }

    let sample = "1ABCDEFGH23456789"
    func testCANVIN() throws {
        let row: [UInt8] = [0x49,2,1] + Array(sample.utf8)
        XCTAssertEqual(try ReleaseChecks.vin([row,row], can: true), sample)
        XCTAssertThrowsError(try ReleaseChecks.vin([row, Array(row.dropLast()) + [48]], can: true))
        XCTAssertThrowsError(try ReleaseChecks.vin([row + [0]], can: true))
        XCTAssertThrowsError(try ReleaseChecks.vin([[0x49,2,1] + Array(repeating: 48, count: 17)], can: true))
    }

    func testLegacyVIN() throws {
        let data: [UInt8] = [0,0,0] + Array(sample.utf8)
        var rows = [[UInt8]]()
        for i in 0..<5 {
            let start = 4*i
            rows.append([0x49,2,UInt8(i+1)] + Array(data[start..<(start+4)]))
        }
        XCTAssertEqual(try ReleaseChecks.vin(rows, can: false), sample)
        XCTAssertThrowsError(try ReleaseChecks.vin(rows, can: true))
        rows.swapAt(1,2)
        XCTAssertThrowsError(try ReleaseChecks.vin(rows, can: false))
    }

    func testHeaderlessMeasurementsAreUnambiguous() throws {
        XCTAssertEqual(try ReleaseChecks.single("410C1234\r410C1234", pid: 12), [18,52])
        for raw in ["410C12","410C1234\r410C5678","410D1234","410C1234\rSTOPPED","410C123400","NO DATA"] {
            XCTAssertThrowsError(try ReleaseChecks.single(raw, pid: 12))
        }
        XCTAssertEqual(try ReleaseChecks.bitmap("4100FF000001\r4100A1000100", pid: 0), [161,0,0,0])
        XCTAssertThrowsError(try ReleaseChecks.bitmap("410101020304", pid: 1))
    }

    func testInterleavedCANReplies() throws {
        let text = "03\r7E8 10 08 43 03 01 23 02 34\r7E9 02 43 00 AA AA AA AA AA\r7E8 21 C1 23 FF FF FF FF FF"
        let results = try ResponderDiagnostics.decode(text, command: "03", bits: 11)
        XCTAssertEqual(results["7E8"], [0x43,3,1,0x23,2,0x34,0xC1,0x23])
        XCTAssertEqual(results["7E9"], [0x43,0])
    }

    func testCAN29Headers() throws {
        for header in ["18 DA F1 10","18DAF110"] {
            let rows = try ResponderDiagnostics.decode(header + " 02 47 00", command: "07", bits: 29)
            XCTAssertEqual(rows["18DAF110"], [0x47,0])
        }
    }

    func testInvalidFramesAndRoutes() {
        for raw in ["7E8 10 08 43 03 01 23 02 34","7E8 10 08 43 03 01 23 02 34\r7E8 22 00 01",
                    "7E8 02 43","7E8 02 43 00\r7E8 02 43 00","7E8 21 01 02","7E8 02 43 00\rSTOPPED",
                    "7E0 02 43 00","18DAF110 02 43 00","7E8 02 43 +0","7E8 00","7E8 02 43 00\r7E8 21 FF"] {
            XCTAssertThrowsError(try ResponderDiagnostics.decode(raw, command: "03", bits: 11), raw)
        }
        XCTAssertThrowsError(try ResponderDiagnostics.decode("18DA10F1 02 43 00", command: "03", bits: 29))
    }

    func testSequenceWrap() throws {
        var frames: [[UInt8]] = [[0x10,118,0x43,58,1,2,3,4]]
        for i in 1...16 { frames.append([0x20 | UInt8(i % 16),1,2,3,4,5,6,7]) }
        XCTAssertEqual(try ResponderDiagnostics.assemble(frames).count, 118)
        frames.append([0x21,0])
        XCTAssertThrowsError(try ResponderDiagnostics.assemble(frames))
    }

    private func evidence(_ code: String = "A6") throws -> StandardOBDSessionEvidence {
        .init(sessionID: UUID(), observation: try ELMProtocolObservation(reply: code))
    }

    func testSessionAndPartialCoverage() async throws {
        var commands = [String]()
        let result = try await ResponderDiagnostics.capture(initial: evidence(), current: { true },
            invalidate: { XCTFail() }) { cmd in
            commands.append(cmd)
            switch cmd {
            case "ATDPN": return "A6"
            case "0101": return "7E8 06 41 01 81 00 00 00\r7E9 06 41 01 00 00 00 00"
            case "03": return "7E8 04 43 01 03 00\r7E9 02 43 00"
            case "07": return "NO DATA"
            case "0A": return "7E8 02 4A 00\r7E9 02 43 00"
            default: return "OK"
            }
        }
        XCTAssertEqual(commands, ["ATDPN","ATS1","ATH1","0101","03","07","0A","ATH0","ATS0","ATDPN"])
        XCTAssertEqual(result.rejected, ["0A"])
        XCTAssertEqual(result.rows.map(\.id), ["7E8","7E9"])
        XCTAssertEqual(result.rows.first?.codes[3], ["P0300"])
        XCTAssertEqual(result.rows.last?.codes[3], [])
        XCTAssertNil(result.rows.first?.codes[10])
        XCTAssertFalse(result.rows[0].warning)
        XCTAssertTrue(result.report.contains("нет ответа"))
        XCTAssertFalse(result.report.contains(result.session.uuidString))
    }

    func testCountMismatchAndOmittedModes() async throws {
        let value = try await ResponderDiagnostics.capture(initial: evidence("7"), current: { true },
            invalidate: { XCTFail() }) { cmd in
            if cmd == "ATDPN" { return "7" }
            if cmd == "0101" { return "18 DA F1 0A 06 41 01 81 00 00 00" }
            if cmd == "03" { return "18DAF10A 02 43 00" }
            if cmd == "07" { return "18DAF10A 02 47 01" }
            return cmd == "0A" ? "NO DATA" : "OK"
        }
        XCTAssertTrue(value.rows[0].warning)
        XCTAssertEqual(value.rejected, ["07"])
    }

    func testNoDataRestoresWithoutInventingRows() async throws {
        var sent = [String]()
        do {
            _ = try await ResponderDiagnostics.capture(initial: evidence(), current: { true },
                invalidate: { XCTFail() }) { cmd in
                sent.append(cmd)
                if cmd == "ATDPN" { return "6" }
                return cmd.hasPrefix("AT") ? "OK" : "NO DATA"
            }
            XCTFail()
        } catch ResponderDiagnostics.Failure.missing {}
        XCTAssertEqual(Array(sent.suffix(3)), ["ATH0","ATS0","ATDPN"])
    }

    func testInvalidConfigurationOrChangedProtocolClosesSession() async throws {
        for failing in ["ATS1","ATH1","ATH0","ATS0","end"] {
            var closed = false
            var checks = 0
            do {
                _ = try await ResponderDiagnostics.capture(initial: evidence(), current: { true },
                    invalidate: { closed = true }) { cmd in
                    if cmd == "ATDPN" { checks += 1; return checks == 1 ? "6" : "7" }
                    return cmd == failing ? "?" : "OK"
                }
                XCTFail()
            } catch { XCTAssertTrue(closed) }
        }
    }

    func testNeverAffectsReplacementSession() async throws {
        var active = true
        var sent = [String]()
        do {
            _ = try await ResponderDiagnostics.capture(initial: evidence(), current: { active },
                invalidate: { XCTFail() }) { cmd in
                sent.append(cmd)
                if cmd == "ATH1" { active = false }
                return cmd == "ATDPN" ? "6" : "OK"
            }
            XCTFail()
        } catch ResponderDiagnostics.Failure.changed {}
        XCTAssertEqual(sent, ["ATDPN","ATS1","ATH1"])
    }

    func testUnsupportedProtocolDoesNotSend() async throws {
        do {
            _ = try await ResponderDiagnostics.capture(initial: evidence("3"), current: { true },
                invalidate: { XCTFail() }) { _ in XCTFail(); return "" }
            XCTFail()
        } catch ResponderDiagnostics.Failure.unsupported {}
    }
}
