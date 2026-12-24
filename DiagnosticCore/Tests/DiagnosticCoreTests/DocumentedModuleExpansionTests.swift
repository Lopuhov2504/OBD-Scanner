import XCTest
@testable import DiagnosticCore

final class DocumentedModuleExpansionTests: XCTestCase {
    func testNewPowertrainsRemainReferenceExamples() throws {
        let cases: [(String, String, String, Int, Int)] = [
            ("Alfa Romeo", "Giulietta", "MY2016", 2016, 6),
            ("Fiat / Fiat Professional", "500L", "BF", 2015, 2),
            ("Lancia", "Voyager", "Германия 2013", 2013, 2),
            ("Abarth", "500e", "Великобритания 2023", 2023, 1),
            ("Dodge / RAM", "Dart", "PF", 2013, 4),
            ("Chrysler", "PT Cruiser", "PT", 2009, 2),
            ("Jeep", "Wrangler", "JL", 2018, 2),
            ("Peugeot", "2008", "Польша 2023", 2023, 3),
            ("Citroën", "C3 Aircross", "Польша 2021", 2021, 4)
        ]
        XCTAssertEqual(Set(cases.map { $0.0 }), Set(ReferenceVehicleIndex.brands))
        for (brand, model, generation, year, count) in cases {
            XCTAssertTrue(ReferenceGenerationIndex.referenceYears(brand: brand, model: model, code: generation).contains(year))
            let examples = ReferencePowertrainIndex.examples(brand: brand, model: model, generation: generation, year: year)
            XCTAssertEqual(examples.count, count)
            XCTAssertTrue(examples.allSatisfy { $0.source.hasPrefix("https://") })
            XCTAssertTrue(ReferencePowertrainIndex.examples(brand: brand, model: model, generation: "", year: year).isEmpty)
            let scope = VehicleDiagnosticScope(brand: brand, model: model, generation: generation, modelYear: year, engine: try XCTUnwrap(examples.first).engine)
            for family in VehicleECUFamily.allCases {
                XCTAssertTrue(VehicleECUIndex.production.associations(for: scope, family: family).isEmpty)
            }
        }
        let summary = VehicleCatalogCoverageSummary.current
        XCTAssertGreaterThanOrEqual(summary.generationCount, 60)
        XCTAssertGreaterThanOrEqual(summary.powertrainCount, 119)
        XCTAssertGreaterThanOrEqual(summary.modelsWithGenerations, 56)
        XCTAssertGreaterThanOrEqual(summary.modelsWithPowertrains, 56)
    }

    func testDocumentedModulesDoNotEnableDiagnosticRoutes() throws {
        let expected: [(String, String, String, Int, Int, VehicleECUFamily)] = [
            ("4c-2015-bcm", "Alfa Romeo", "4C", 2015, 2015, .body),
            ("500l-2015-pcm", "Fiat / Fiat Professional", "500L", 2015, 2015, .engine),
            ("lancia-voyager-airbag", "Lancia", "Voyager", 2012, 2013, .srs),
            ("abarth500e-cluster-26", "Abarth", "500e", 2025, 2026, .cluster),
            ("dart-2013-2015-pcm", "Dodge / RAM", "Dart", 2013, 2015, .engine),
            ("pt-cruiser-2004-2010-pcm", "Chrysler", "PT Cruiser", 2004, 2010, .engine),
            ("wrangler-jl-2018-pcm", "Jeep", "Wrangler", 2018, 2018, .engine),
            ("peugeot-2008-2022-23-ecu", "Peugeot", "2008", 2022, 2023, .engine),
            ("c3aircross-2022-23-ecu", "Citroën", "C3 Aircross", 2022, 2023, .engine)
        ]
        XCTAssertEqual(Set(expected.map { $0.1 }), Set(ReferenceVehicleIndex.brands))
        for (id, brand, model, first, last, family) in expected {
            let item = try XCTUnwrap(DocumentedECUIndex.entries.first { $0.id == id })
            XCTAssertEqual(item.years, first...last)
            XCTAssertEqual(item.family, family)
            XCTAssertTrue(ReferenceVehicleIndex.models(for: brand).contains { $0.model == model })
            XCTAssertTrue(DocumentedECUIndex.references(brand: brand, model: model, year: first, family: family).contains { $0.id == id })
            XCTAssertFalse(DocumentedECUIndex.references(brand: brand, model: model, year: last + 1, family: family).contains { $0.id == id })
            XCTAssertTrue(DocumentedECUIndex.references(brand: brand, model: model, year: nil, family: family).isEmpty)
            XCTAssertFalse(item.condition.isEmpty)
            XCTAssertTrue(item.source.hasPrefix("https://"))
        }
        XCTAssertGreaterThanOrEqual(DocumentedECUIndex.entries.count, 43)
        XCTAssertTrue(VehicleECUIndex.production.entries.isEmpty)
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
    }
}
