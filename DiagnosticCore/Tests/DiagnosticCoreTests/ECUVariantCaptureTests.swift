import XCTest
@testable import DiagnosticCore

final class ECUVariantCaptureTests: XCTestCase {
    func testVariantReferenceIsNotExecutable() throws {
        let row = try XCTUnwrap(ECUVariantCaptureIndex.references(brand: "Fiat / Fiat Professional", model: "500").first)
        XCTAssertEqual(row.protocolValue, .can29Bit500)
        XCTAssertEqual(row.requestID, 0x18DA30F1)
        XCTAssertEqual(row.responseID, 0x18DAF130)
        XCTAssertTrue(ECUVariantCaptureIndex.references(brand: "Abarth", model: "500").isEmpty)
        XCTAssertTrue(ECUVariantCaptureIndex.references(brand: "Fiat / Fiat Professional", model: "500L").isEmpty)
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
    }
    func testStandardMeaningDoesNotImplyVehicleSupport() throws {
        XCTAssertEqual(UDSIdentificationReference.entries.count, 9)
        XCTAssertEqual(Set(UDSIdentificationReference.entries.map(\.id)).count, 9)
        XCTAssertEqual(UDSIdentificationReference.entries.first { $0.id == 0xF193 }?.meaning, "Версия аппаратной части поставщика")
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
    }
}
