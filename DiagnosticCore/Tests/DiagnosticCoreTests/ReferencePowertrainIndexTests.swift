import XCTest
@testable import DiagnosticCore

final class ReferencePowertrainIndexTests: XCTestCase {
    func testIntegrity() {
        let entries = ReferencePowertrainIndex.entries
        XCTAssertEqual(Set(entries.map(\.brand)), Set(ReferenceVehicleIndex.brands))
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        for item in entries {
            XCTAssertTrue(ReferenceGenerationIndex.generations(brand: item.brand, model: item.model)
                .contains { $0.code == item.generation })
            XCTAssertTrue(item.source.hasPrefix("https://"))
            XCTAssertFalse(item.engine.isEmpty)
            if let liters = item.liters { XCTAssertGreaterThan(liters, 0) }
        }
    }

    func testModelYearAndGenerationScope() {
        let matches = ReferencePowertrainIndex.examples(brand: "Jeep", model: "Grand Cherokee", generation: "WK2", year: 2014)
        XCTAssertEqual(matches.map(\.id), ["wk2-2014-v6", "tsb-WK-2014-EHD"])
        XCTAssertTrue(ReferencePowertrainIndex.examples(brand: "Jeep", model: "Grand Cherokee", generation: "WK2", year: 2015).isEmpty)
        XCTAssertTrue(ReferencePowertrainIndex.examples(brand: "Jeep", model: "Wrangler", generation: "WK2", year: 2014).isEmpty)
        XCTAssertTrue(ReferencePowertrainIndex.examples(brand: "Jeep", model: "Grand Cherokee", generation: "", year: 2014).isEmpty)
    }

    func testUnknownYearIsNotConfirmedYear() {
        let examples = ReferencePowertrainIndex.examples(brand: "Lancia", model: "Ypsilon", generation: "312", year: 2017)
        XCTAssertFalse(examples.isEmpty)
        XCTAssertTrue(examples.allSatisfy { $0.modelYear == nil })
    }
}
