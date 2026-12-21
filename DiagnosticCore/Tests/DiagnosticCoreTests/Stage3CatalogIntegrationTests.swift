import XCTest
@testable import DiagnosticCore

final class Stage3CatalogIntegrationTests: XCTestCase {
    func testEveryReferenceResolvesToItsParent() throws {
        let models = ReferenceVehicleIndex.entries
        let generations = ReferenceGenerationIndex.entries
        let powertrains = ReferencePowertrainIndex.entries
        _ = try CoverageCatalog(entries: models)
        XCTAssertEqual(Set(models.map { $0.brand + "|" + $0.model }).count, models.count)
        XCTAssertEqual(Set(generations.map(\.id)).count, generations.count)
        XCTAssertEqual(Set(powertrains.map(\.id)).count, powertrains.count)
        for generation in generations {
            XCTAssertEqual(models.filter { $0.brand == generation.brand && $0.model == generation.model }.count, 1)
            XCTAssertFalse(generation.years.isEmpty)
        }
        for item in powertrains {
            let parents = generations.filter {
                $0.brand == item.brand && $0.model == item.model && $0.code == item.generation
            }
            XCTAssertEqual(parents.count, 1)
            if let year = item.modelYear {
                XCTAssertTrue(parents.first?.years.contains(year) == true)
            }
        }
    }

    func testCoverageCountsAreNotCompatibilityClaims() {
        let summary = VehicleCatalogCoverageSummary.current
        XCTAssertEqual(summary.brandCount, 9)
        XCTAssertEqual(summary.modelCount, ReferenceVehicleIndex.entries.count)
        XCTAssertEqual(summary.generationCount, ReferenceGenerationIndex.entries.count)
        XCTAssertEqual(summary.powertrainCount, ReferencePowertrainIndex.entries.count)
        XCTAssertLessThanOrEqual(summary.modelsWithGenerations, summary.modelCount)
        XCTAssertLessThanOrEqual(summary.modelsWithPowertrains, summary.modelsWithGenerations)
        XCTAssertEqual(summary.documentedECUCount, 0)
        XCTAssertEqual(summary.vehicleTestedCount, 0)
    }

    func testVehicleSelectionDoesNotUnlockDiagnosticRoutes() throws {
        let data = try XCTUnwrap("""
            {"Results":[{"Make":"JEEP","Model":"Grand Cherokee","ModelYear":"2014"}]}
            """.data(using: .utf8))
        let suggestion = try VINCatalogLookup.decode(data)
        let generations = ReferenceGenerationIndex.generations(brand: suggestion.brand, model: suggestion.model)
        let generation = try XCTUnwrap(generations.first { $0.years.contains(suggestion.modelYear) })
        let variants = ReferencePowertrainIndex.examples(brand: suggestion.brand, model: suggestion.model,
            generation: generation.code, year: suggestion.modelYear)
        let variant = try XCTUnwrap(variants.first)
        let scope = VehicleDiagnosticScope(brand: suggestion.brand, model: suggestion.model,
            generation: generation.code, modelYear: suggestion.modelYear, engine: variant.engine)
        XCTAssertTrue(scope.isComplete)
        for family in VehicleECUFamily.allCases {
            XCTAssertTrue(VehicleECUIndex.production.associations(for: scope, family: family).isEmpty)
        }
        XCTAssertTrue(VerifiedECURouteCatalog.empty.routes.isEmpty)
    }
}
