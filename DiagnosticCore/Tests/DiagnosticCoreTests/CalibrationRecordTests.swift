import Foundation
import XCTest
@testable import DiagnosticCore

final class CalibrationRecordTests: XCTestCase {
    func testCalibrationRecordsAndNames() throws {
        let bytes = [UInt8](repeating: 65, count: 16)
        let data: [UInt8] = [73,4,2] + bytes + bytes
        XCTAssertEqual(try CalibrationRecord.decodeCAN(pid: 4, responses: [data]).count, 2)
        let name: [UInt8] = [73,10,1,80,67,77] + [UInt8](repeating: 0,count: 17)
        XCTAssertEqual(try CalibrationRecord.decodeCAN(pid: 10, responses: [name]), ["PCM"])
    }

    func testCVNIsSplitAndSorted() throws {
        XCTAssertEqual(try CalibrationRecord.decodeCAN(pid: 6, responses: [[73,6,2,255,1,0,2,1,2,3,4]]),
                       ["01020304","FF010002"])
    }

    func testWrongPidTruncatedAndInvalidText() {
        for bytes: [UInt8] in [[73,6,0],[73,6,1,1,2,3],[73,6,2,1,2,3,4],[73,4,1,1,2,3,4],[72,6,1,1,2,3,4]] {
            XCTAssertThrowsError(try CalibrationRecord.decodeCAN(pid: 6, responses: [bytes]))
        }
        let bad: [UInt8] = [73,4,1,65,0,66] + [UInt8](repeating: 0,count: 13)
        XCTAssertThrowsError(try CalibrationRecord.decodeCAN(pid: 4, responses: [bad]))
    }

    func testArchiveComparisonSkipsMissingData() throws {
        let old = try CalibrationRecord(time: Date(timeIntervalSince1970: 1), protocolCode: "6",
                                        groups:["04":["B","A"],"06":["12345678"]])
        let new = try CalibrationRecord(time: Date(timeIntervalSince1970: 2), protocolCode: "6",
                                        groups:["04":["A","B"],"06":["22345678"]])
        let restored = try CalibrationRecord.restore(JSONEncoder().encode(old))
        XCTAssertEqual(restored, old)
        let result = try new.comparison(with: restored)
        XCTAssertTrue(result.contains("CAL ID · совпадает"))
        XCTAssertTrue(result.contains("CVN · значения различаются"))
        XCTAssertTrue(result.contains("Имя блока · недостаточно данных"))
        XCTAssertThrowsError(try old.comparison(with: new))
        let other = try CalibrationRecord(time: Date(), protocolCode:"7", groups:["04":["C"]])
        XCTAssertThrowsError(try other.comparison(with: old))
    }

    func testInvalidArchives() {
        XCTAssertThrowsError(try CalibrationRecord.restore(Data()))
        XCTAssertThrowsError(try CalibrationRecord(time: Date(), protocolCode:"6", groups:["06":["invalid"]]))
        XCTAssertThrowsError(try CalibrationRecord(time: Date(), protocolCode:"4", groups:["04":["ABC"]]))
        XCTAssertThrowsError(try CalibrationRecord(time: Date(), protocolCode:"6", groups:[:]))
    }
}
