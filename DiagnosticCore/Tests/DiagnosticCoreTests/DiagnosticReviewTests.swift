import Foundation
import XCTest
@testable import DiagnosticCore

final class DiagnosticReviewTests: XCTestCase {
    func testModeAndCodeFamilies() throws {
        for mode: UInt8 in [3,7,10] {
            let frame: [UInt8] = [mode+64,4,0x06,6,0x41,0x12,0x83,0x15,0xC0,0x10]
            XCTAssertEqual(try DiagnosticReview.codes(mode: mode, can: true, payloads: [frame,frame]),
                ["P0606","C0112","B0315","U0010"])
        }
        XCTAssertEqual(try DiagnosticReview.codes(mode: 3, can: false, payloads: [[67,1,2,0,0,0,0]]), ["P0102"])
        XCTAssertTrue(try DiagnosticReview.codes(mode: 3, can: true, payloads: [[67,0]]).isEmpty)
    }

    func testInvalidRepliesAreNotCleanScans() {
        let invalid: [[[UInt8]]] = [[],[[]],[[67]],[[67,1]],[[67,0,1,1]],[[67,1,0,0]],
            [[67,0],[71,0]],[[67,2,1,1]],[[127,3,17]]]
        for rows in invalid {
            XCTAssertThrowsError(try DiagnosticReview.codes(mode:3,can:true,payloads:rows))
        }
        XCTAssertThrowsError(try DiagnosticReview.codes(mode:7,can:false,payloads:[[71,0]]))
    }

    let vin = "1C4RJFAG0EC123456"
    func sample(_ id: String, _ stamp: Double, _ data: [UInt8:Set<String>]) -> DiagnosticReview.Snapshot {
        .init(vin:id,date:Date(timeIntervalSince1970: stamp),mil:false,data:data)
    }
    func testReportSeparatesMissingModesAndExcludesVIN() throws {
        let s = try DiagnosticReview.compare(sample(vin,1,[3:["P0102","P0101"],7:["P0606"]]),
                                             sample(vin,2,[3:["P0101","P0103"]]))
        XCTAssertTrue(s.contains("Повторились · P0101"))
        XCTAssertTrue(s.contains("Не повторились · P0102"))
        XCTAssertTrue(s.contains("Впервые в этой паре · P0103"))
        XCTAssertFalse(s.contains("P0606"))
        XCTAssertFalse(s.contains(vin))
        XCTAssertTrue(s.contains("Сравнение недоступно"))
    }
    func testRejectsWrongIdentityOrderAndOldRecords() {
        let a = sample(vin,1,[3:[]])
        for b in [sample(vin,0,[3:[]]),sample("",2,[3:[]]),sample(vin,2,[:]),sample("1C4RJFAG0EC123457",2,[3:[]])] {
            XCTAssertThrowsError(try DiagnosticReview.compare(a,b))
        }
    }
    func testAllBrandGroupsHaveReferencesOnly() {
        XCTAssertEqual(Set(DocumentedECUIndex.entries.map(\.brand)),Set(ReferenceVehicleIndex.brands))
        for family in [VehicleECUFamily.engine,.transmission] {
            XCTAssertFalse(DocumentedECUIndex.references(brand:"Jeep",model:"Grand Cherokee",year:2014,family:family).isEmpty)
        }
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
    }
}
