import XCTest
@testable import DiagnosticCore

final class NineBrandCatalogExpansionTests: XCTestCase {
    func testNineBrandExpansionHasDocumentedParentsAndNoRoutes() throws {
        let cases: [(String, String, String, Int, VehicleECUFamily)] = [
            ("Alfa Romeo", "Junior", "Италия 2024", 2024, .abs),
            ("Fiat / Fiat Professional", "Grande Panda", "Серия 2025", 2025, .abs),
            ("Lancia", "Thema", "Серия 2011", 2011, .abs),
            ("Abarth", "695", "MY2022", 2022, .abs),
            ("Dodge / RAM", "Challenger", "LC", 2014, .engine),
            ("Chrysler", "Voyager", "RU", 2021, .body),
            ("Jeep", "Gladiator", "Серия MY2020", 2020, .abs),
            ("Peugeot", "408", "Великобритания 2023", 2023, .abs),
            ("Citroën", "C5 X", "Великобритания 2022", 2022, .abs)
        ]
        XCTAssertEqual(Set(cases.map { $0.0 }), Set(ReferenceVehicleIndex.brands))
        for (brand, model, generation, year, family) in cases {
            XCTAssertTrue(ReferenceVehicleIndex.models(for: brand).contains { $0.model == model })
            XCTAssertEqual(ReferenceGenerationIndex.referenceYears(brand: brand, model: model, code: generation), [year])
            let examples = ReferencePowertrainIndex.examples(brand: brand, model: model, generation: generation, year: year)
            XCTAssertFalse(examples.isEmpty)
            let refs = DocumentedECUIndex.references(brand: brand, model: model, year: year, family: family)
            XCTAssertFalse(refs.isEmpty)
            XCTAssertTrue(refs.allSatisfy { $0.source.hasPrefix("https://") && !$0.condition.isEmpty })
            XCTAssertTrue(DocumentedECUIndex.references(brand: brand, model: model, year: nil, family: family).isEmpty)
            let engine = try XCTUnwrap(examples.first).engine
            let scope = VehicleDiagnosticScope(brand: brand, model: model, generation: generation, modelYear: year, engine: engine)
            XCTAssertTrue(VehicleECUIndex.production.associations(for: scope, family: family).isEmpty)
        }
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
        let summary = VehicleCatalogCoverageSummary.current
        XCTAssertGreaterThanOrEqual(summary.generationCount, 51)
        XCTAssertGreaterThanOrEqual(summary.powertrainCount, 93)
        XCTAssertGreaterThanOrEqual(summary.modelsWithGenerations, 48)
        XCTAssertGreaterThanOrEqual(summary.modelsWithPowertrains, 47)
        XCTAssertGreaterThanOrEqual(DocumentedECUIndex.entries.count, 34)
    }
}
