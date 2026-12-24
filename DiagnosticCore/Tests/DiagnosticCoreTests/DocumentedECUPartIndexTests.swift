import XCTest
@testable import DiagnosticCore

final class DocumentedECUPartIndexTests: XCTestCase {
    func testDocumentedPartsCoverNineGroupsAndRemainScoped() throws {
        let entries = DocumentedECUPartIndex.entries
        XCTAssertEqual(Set(entries.map(\.brand)), Set(ReferenceVehicleIndex.brands))
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        XCTAssertGreaterThanOrEqual(entries.count, 18)
        for row in entries {
            XCTAssertTrue(ReferenceVehicleIndex.models(for: row.brand).contains { $0.model == row.model })
            XCTAssertTrue(row.source.hasPrefix("https://"))
            XCTAssertFalse(row.condition.isEmpty)
            XCTAssertNotNil(DocumentedECUPartIndex.normalizedNumber(row.number))
            let scoped = DocumentedECUPartIndex.references(brand: row.brand, model: row.model, year: row.years.lowerBound, family: row.family)
            XCTAssertTrue(DocumentedECUPartIndex.matches(row.number, within: scoped).contains { $0.id == row.id })
            XCTAssertFalse(DocumentedECUPartIndex.references(brand: row.brand, model: row.model, year: row.years.upperBound + 1, family: row.family).contains { $0.id == row.id })
            XCTAssertTrue(DocumentedECUPartIndex.references(brand: row.brand, model: row.model, year: nil, family: row.family).isEmpty)
            XCTAssertTrue(DocumentedECUPartIndex.references(brand: row.brand, model: "", year: row.years.lowerBound, family: row.family).isEmpty)
            let other: VehicleECUFamily = row.family == .engine ? .srs : .engine
            XCTAssertFalse(DocumentedECUPartIndex.references(brand: row.brand, model: row.model, year: row.years.lowerBound, family: other).contains { $0.id == row.id })
        }
        let alfa = DocumentedECUPartIndex.references(brand: "Alfa Romeo", model: "MiTo", year: 2010, family: .engine)
        XCTAssertEqual(DocumentedECUPartIndex.matches("0 281 015 573", within: alfa).map(\.id), ["mito-edc16c39"])
        XCTAssertTrue(alfa.allSatisfy { $0.yearBasis == .catalogPeriod && $0.kind == .supplier })
        let dodge = DocumentedECUPartIndex.references(brand: "Dodge / RAM", model: "Charger", year: 2018, family: .engine)
        XCTAssertEqual(DocumentedECUPartIndex.matches("csbku877aa", within: dodge).map(\.id), ["charger-u87"])
        XCTAssertTrue(dodge.allSatisfy { $0.kind == .campaignService && $0.yearBasis == .modelYear })
        let a = DocumentedECUPartIndex.references(brand: "Abarth", model: "124 Spider", year: 2018, family: .srs)
        XCTAssertEqual(DocumentedECUPartIndex.matches("68332579AA", within: a).first?.kind, .recalledEquipment)
    }

    func testExactNormalizationRejectsPartialAndConfusableInputs() {
        let refs = DocumentedECUPartIndex.entries
        XCTAssertEqual(DocumentedECUPartIndex.normalizedNumber("0 281 015 573"), "0281015573")
        XCTAssertEqual(DocumentedECUPartIndex.normalizedNumber("1940 vs"), "1940VS")
        for value in ["", "  ", "028101", "281015573", "028101557", "02810155730", "0-281-015-573", "０２８１０１５５７３", "CSBKU877АА", "0281015573\n", String(repeating: "A", count: 65)] {
            XCTAssertTrue(DocumentedECUPartIndex.matches(value, within: refs).isEmpty, value)
        }
        XCTAssertEqual(DocumentedECUPartIndex.matches("0281015573", within: refs).count, 2)
        XCTAssertEqual(DocumentedECUPartIndex.matches("1939xw", within: refs).map(\.id), ["c3-oem"])
        XCTAssertTrue(DocumentedECUPartIndex.matches("0281015573", within: []).isEmpty)
    }

    func testSupplierPowertrainsDoNotInferModelYearOrDiagnosticRoutes() {
        let scopes = [
            ("Alfa Romeo", "MiTo", "955", 2008, 2),
            ("Lancia", "Delta", "844", 2008, 1),
            ("Peugeot", "207", "A7", 2006, 1),
            ("Citroën", "C3", "A31", 2005, 1)
        ]
        for (brand, model, code, year, count) in scopes {
            XCTAssertTrue(ReferenceGenerationIndex.referenceYears(brand: brand, model: model, code: code).contains(year))
            let examples = ReferencePowertrainIndex.examples(brand: brand, model: model, generation: code, year: year)
            XCTAssertEqual(examples.count, count)
            XCTAssertTrue(examples.allSatisfy { $0.modelYear == nil && $0.source.hasPrefix("https://") })
        }
        XCTAssertTrue(VehicleECUIndex.production.entries.isEmpty)
        XCTAssertTrue(ECURouteEvidenceIndex.production.records.isEmpty)
        XCTAssertTrue(ECUIdentificationCatalog.production.entries.isEmpty)
    }
}
