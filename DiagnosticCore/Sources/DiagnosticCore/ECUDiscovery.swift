import Foundation

/// An independently verified transport target for a single ECU. A list of ECU family
/// names is NOT enough to create a route; no addresses are invented from the make.
public struct VerifiedECURoute: Equatable, Codable, Identifiable {
    public let id: String
    public let brand: String
    public let model: String
    public let requestCANID: UInt32
    public let responseCANID: UInt32
    public let evidence: String

    public init(id: String, brand: String, model: String,
                requestCANID: UInt32, responseCANID: UInt32, evidence: String) {
        self.id = id
        self.brand = brand
        self.model = model
        self.requestCANID = requestCANID
        self.responseCANID = responseCANID
        self.evidence = evidence
    }
}

public enum RouteValidationError: Error, Equatable {
    case emptyField
    case duplicateRoute(String)
    case duplicateResponseAddress(UInt32)
    case invalidCANAddress
    case identicalAddresses
}

/// Routes must be derived from independently validated captures or authorized specs.
/// Empty registry is intentional until we have that evidence.
public struct VerifiedECURouteCatalog {
    public let routes: [VerifiedECURoute]

    public init(routes: [VerifiedECURoute]) throws {
        var ids = Set<String>()
        var responseAddresses = Set<UInt32>()
        for route in routes {
            guard ![route.id, route.brand, route.model, route.evidence].contains(where: {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) else { throw RouteValidationError.emptyField }
            guard ids.insert(route.id).inserted else {
                throw RouteValidationError.duplicateRoute(route.id)
            }
            guard route.requestCANID <= 0x1FFFFFFF,
                  route.responseCANID <= 0x1FFFFFFF else {
                throw RouteValidationError.invalidCANAddress
            }
            guard route.requestCANID != route.responseCANID else {
                throw RouteValidationError.identicalAddresses
            }
            guard responseAddresses.insert(route.responseCANID).inserted else {
                throw RouteValidationError.duplicateResponseAddress(route.responseCANID)
            }
        }
        self.routes = routes
    }

    public func routes(brand: String, model: String) -> [VerifiedECURoute] {
        routes.filter {
            $0.brand.compare(brand, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame &&
            $0.model.compare(model, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
    }

    public static let empty: VerifiedECURouteCatalog = {
        // Valid empty catalog: no ECU addresses have yet been established in this project.
        try! VerifiedECURouteCatalog(routes: [])
    }()
}

/// Explicit state for a read-only ECU detection pass. No automatic CAN writes occur.
/// A transport-specific executor must separately validate the adapter and vehicle.
public enum ECUDiscoveryState: Equatable {
    case notStarted
    case awaitingReadOnlyResponse(UInt32)
    case identified(UInt32)
    case rejected(UInt32)
    case timedOut(UInt32)
}

public struct ECUDiscoverySession {
    public private(set) var state: ECUDiscoveryState = .notStarted
    public private(set) var records: [UInt32: RequestResult] = [:]
    private var pipeline = DiagnosticPipeline()

    public init() {}

    /// Can be called only after supplying an independently verified response address.
    /// The caller is responsible for sending the separately constructed read-only request.
    public mutating func beginRead(_ request: DiagnosticRequest, now: TimeInterval) throws {
        try pipeline.begin(request, now: now)
        state = .awaitingReadOnlyResponse(request.responseAddress)
    }

    public mutating func consume(address: UInt32, canData: [UInt8],
                                 now: TimeInterval) throws -> RequestResult? {
        let result = try pipeline.receive(address: address, canData: canData, now: now)
        if let result {
            records[address] = result
            switch result {
            case .positive:
                state = .identified(address)
            case .negative:
                state = .rejected(address)
            case .timedOut:
                state = .timedOut(address)
            }
        }
        return result
    }

    @discardableResult
    public mutating func expire(now: TimeInterval) -> [UInt32] {
        let expired = pipeline.expire(now: now)
        for address in expired {
            records[address] = .timedOut
            state = .timedOut(address)
        }
        return expired
    }

    public mutating func cancel() {
        pipeline.cancelAll()
        state = .notStarted
    }
}
