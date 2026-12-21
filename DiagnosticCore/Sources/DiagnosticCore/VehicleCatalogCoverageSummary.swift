import Foundation

/// Counts actual reference data, not supported vehicles or completed diagnostics.
public struct VehicleCatalogCoverageSummary: Equatable {
    public let brandCount: Int
    public let modelCount: Int
    public let generationCount: Int
    public let powertrainCount: Int
    public let modelsWithGenerations: Int
    public let modelsWithPowertrains: Int
    public let documentedECUCount: Int
    public let vehicleTestedCount: Int

    public static var current: VehicleCatalogCoverageSummary {
        let models = ReferenceVehicleIndex.entries
        let generations = ReferenceGenerationIndex.entries
        let powertrains = ReferencePowertrainIndex.entries
        return .init(brandCount: ReferenceVehicleIndex.brands.count,
            modelCount: models.count, generationCount: generations.count,
            powertrainCount: powertrains.count,
            modelsWithGenerations: models.filter { model in
                generations.contains { $0.brand == model.brand && $0.model == model.model }
            }.count,
            modelsWithPowertrains: models.filter { model in
                powertrains.contains { $0.brand == model.brand && $0.model == model.model }
            }.count,
            documentedECUCount: VehicleECUIndex.production.entries.count,
            vehicleTestedCount: CoverageReport.testedCount(models))
    }
}
