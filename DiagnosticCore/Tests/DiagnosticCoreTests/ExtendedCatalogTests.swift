import Foundation
import XCTest
@testable import DiagnosticCore

final class ExtendedCatalogTests: XCTestCase {
    func testOnlineScopeAndDeduplication() throws {
        let data = Data("""
        {"Results":[{"Make_Name":"RAM","Model_Name":"1500"},{"Make_Name":"ram","Model_Name":"1500"},
        {"Make_Name":"DODGE","Model_Name":"Charger"},{"Make_Name":"RAM","Model_Name":""}]}
        """.utf8)
        let result = try OnlineVehicleCatalog.decode(data, make: "RAM", year: 2020)
        XCTAssertEqual(result.map(\.model), ["RAM 1500"])
        XCTAssertEqual(result.first?.modelYear, 2020)
        XCTAssertNil(OnlineVehicleCatalog.url(make: "Unknown", year: 2020))
        XCTAssertNil(OnlineVehicleCatalog.url(make: "RAM", year: 1995))
        XCTAssertEqual(OnlineVehicleCatalog.makes(for: "Dodge / RAM"), ["Dodge", "RAM"])
    }

    func testReferencesDoNotUnlockRoutes() {
        let refs = DocumentedECUIndex.references(brand: "Alfa Romeo", model: "Giulia", year: 2019, family: .transmission)
        XCTAssertEqual(refs.map(\.name), ["TCM"])
        XCTAssertTrue(DocumentedECUIndex.references(brand: "Alfa Romeo", model: "Giulia", year: 2018, family: .transmission).isEmpty)
        XCTAssertTrue(DocumentedECUIndex.references(brand: "Alfa Romeo", model: "Giulia", year: nil, family: .engine).isEmpty)
        XCTAssertTrue(VehicleECUIndex.production.entries.isEmpty)
    }

    func testExpandedManufacturerReferences() {
        let summary = VehicleCatalogCoverageSummary.current
        XCTAssertGreaterThanOrEqual(summary.generationCount, 27)
        XCTAssertGreaterThanOrEqual(summary.powertrainCount, 41)
        XCTAssertGreaterThanOrEqual(summary.modelsWithGenerations, 24)
        XCTAssertGreaterThanOrEqual(summary.modelsWithPowertrains, 23)
        XCTAssertEqual(Set(ReferenceGenerationIndex.entries.map(\.id)).count, summary.generationCount)
        for ref in DocumentedECUIndex.entries {
            XCTAssertTrue(ReferenceVehicleIndex.models(for: ref.brand).contains { $0.model == ref.model })
        }
    }
}
