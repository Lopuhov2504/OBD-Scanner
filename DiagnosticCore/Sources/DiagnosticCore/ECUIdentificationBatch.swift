import Foundation

/// A bounded identification plan for one exact vehicle/network/ECU route.
/// Community references and standard DID meanings are intentionally not inputs.
public struct ECUIdentificationPlan {
    public enum Failure: Error, Equatable { case noSpecifications, inconsistentSpecifications, sessionChanged }
    public let record: ECURouteEvidenceRecord
    public let specifications: [ECUIdentificationSpec]
    public let sessionID: UUID
    public let addressing: CANAddressingPlan

    public init(recordID: String, scope: VehicleDiagnosticScope, market: String,
                transmission: String, networkID: String,
                session: StandardOBDSessionEvidence,
                routes: ECURouteEvidenceIndex, networks: ECUNetworkInventory,
                catalog: ECUIdentificationCatalog) throws {
        let protocolValue = session.observation.selectedProtocol
        let plan = try ScopedDiagnosticAddressing.plan(recordID: recordID, scope: scope,
            market: market, transmission: transmission, networkID: networkID,
            session: session, currentSessionID: session.sessionID, routes: routes, networks: networks)
        guard let record = routes.references(scope: scope, market: market, transmission: transmission,
            network: networkID, protocolValue: protocolValue).first(where: { $0.id == recordID }) else {
            throw ScopedDiagnosticAddressing.Failure.routeMissing
        }
        let specs = catalog.specifications(scope: scope, protocolValue: protocolValue).filter {
            $0.route == record.route && $0.family == record.family
        }
        guard !specs.isEmpty else { throw Failure.noSpecifications }
        guard specs.count <= ECUIdentificationSpec.Field.allCases.count,
              Set(specs.map(\.did)).count == specs.count,
              Set(specs.map { $0.field.rawValue }).count == specs.count else {
            throw Failure.inconsistentSpecifications
        }
        self.record = record
        self.specifications = ECUIdentificationSpec.Field.allCases.flatMap { field in specs.filter { $0.field == field } }
        self.sessionID = session.sessionID
        self.addressing = plan
    }
}

/// Injected-transport executor for an independently validated, already
/// configured route. No production transport is connected by this increment.
/// A transport timeout aborts the plan; no retry or next request after loss
/// of framing. Negative ECU replies remain separate from missing fields.
public enum ECUIdentificationBatch {
    public static func run(plan: ECUIdentificationPlan, session: StandardOBDSessionEvidence,
                           catalog: ECUIdentificationCatalog, adapter: AdapterCapabilities?,
                           sessionIsCurrent: () -> Bool, now: () -> TimeInterval,
                           progress: (Int, Int) -> Void = { _, _ in },
                           send: (String) async throws -> ELMTransportReply) async throws -> ECUIdentitySnapshot {
        guard session.sessionID == plan.sessionID,
              session.observation.selectedProtocol == plan.record.protocolValue,
              sessionIsCurrent() else { throw ECUIdentificationPlan.Failure.sessionChanged }
        try AdvancedDiagnosticGate.validate(adapter: adapter, route: plan.record.route)
        // Validate the entire plan before the first I/O.
        guard plan.specifications.allSatisfy({ catalog.entries.contains($0) }) else {
            throw ECUIdentificationError.unregisteredSpecification
        }
        var snapshot = ECUIdentitySnapshot(scope: plan.record.scope, route: plan.record.route,
            protocolValue: plan.record.protocolValue)
        progress(0, plan.specifications.count)
        for (index, spec) in plan.specifications.enumerated() {
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw ECUIdentificationPlan.Failure.sessionChanged }
            let value = try await ECUIdentificationReader.read(spec: spec, scope: plan.record.scope,
                observation: session.observation, catalog: catalog, adapter: adapter,
                sessionIsCurrent: sessionIsCurrent, now: now, send: send)
            try snapshot.record(spec: spec, value: value, catalog: catalog)
            progress(index + 1, plan.specifications.count)
            // Do not continue if a reply exceeded its deadline or the ECU
            // reports response pending (there is no pending-response handler).
            if value == .timedOut || value == .negative(0x78) { break }
        }
        try Task.checkCancellation()
        guard sessionIsCurrent() else { throw ECUIdentificationPlan.Failure.sessionChanged }
        return snapshot
    }
}
