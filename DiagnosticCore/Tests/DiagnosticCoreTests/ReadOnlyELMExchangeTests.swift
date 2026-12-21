import XCTest
@testable import DiagnosticCore

final class ReadOnlyELMExchangeTests: XCTestCase {
    private let route = VerifiedECURoute(id: "fixture", brand: "Example", model: "Prototype",
        requestCANID: 0x7E0, responseCANID: 0x7E8, evidence: "synthetic fixture only")
    private let adapter = AdapterCapabilities(supportsCAN: true,
        supportsISO15765FlowControl: true, receivesCANIdentifiers: true,
        canSelectRequestHeader: true)
    private func request(service: UInt8 = 0x22) -> DiagnosticRequest {
        DiagnosticRequest(responseAddress: 0x7E8, service: service, payload: [0xF1, 0x90])
    }

    func testReadThroughTransport() async throws {
        let catalog = try VerifiedECURouteCatalog(routes: [route])
        let result = try await ReadOnlyELMExchange.execute(request: request(),
            route: route, catalog: catalog, adapter: adapter, now: { 0 }) { command in
                XCTAssertEqual(command, "0322F190")
                return try XCTUnwrap(ELMTransportReply(buffer: "0322F190\r7E8 05 62 F1 90 41 42 00 00\r>"))
            }
        XCTAssertEqual(result, .positive([0xF1, 0x90, 0x41, 0x42]))
    }

    func testUnregisteredRouteNeverSends() async throws {
        do {
            _ = try await ReadOnlyELMExchange.execute(request: request(),
                route: route, catalog: .empty, adapter: adapter, now: { 0 }) { _ in
                    XCTFail("Unverified route must not transmit")
                    throw ReadOnlyELMExchangeError.incompleteResponse
                }
            XCTFail("Expected failure")
        } catch {
            XCTAssertEqual(error as? ReadOnlyELMExchangeError, .routeNotRegistered)
        }
    }

    func testWriteNeverSends() async throws {
        let catalog = try VerifiedECURouteCatalog(routes: [route])
        do {
            _ = try await ReadOnlyELMExchange.execute(request: request(service: 0x2E),
                route: route, catalog: catalog, adapter: adapter, now: { 0 }) { _ in
                    XCTFail("Write must not transmit")
                    throw ReadOnlyELMExchangeError.incompleteResponse
                }
            XCTFail("Expected failure")
        } catch {
            XCTAssertEqual(error as? ReadOnlyELMExchangeError, .unsupportedRequest)
        }
    }

    func testUnverifiedAdapterNeverSends() async throws {
        let catalog = try VerifiedECURouteCatalog(routes: [route])
        do {
            _ = try await ReadOnlyELMExchange.execute(request: request(),
                route: route, catalog: catalog, adapter: nil, now: { 0 }) { _ in
                    XCTFail("Unverified adapter must not transmit")
                    throw ReadOnlyELMExchangeError.incompleteResponse
                }
            XCTFail("Expected failure")
        } catch {
            XCTAssertEqual(error as? AdapterGateError, .unverifiedAdapter)
        }
    }

    func testLateReplyTimesOut() async throws {
        let catalog = try VerifiedECURouteCatalog(routes: [route])
        var clock: TimeInterval = 0
        let result = try await ReadOnlyELMExchange.execute(request: request(),
            route: route, catalog: catalog, adapter: adapter, now: { clock }) { _ in
                clock = 3
                return try XCTUnwrap(ELMTransportReply(buffer: "7E8 05 62 F1 90 41 42 00 00>"))
            }
        XCTAssertEqual(result, .timedOut)
    }

    func testExtendedAddressRawFrame() async throws {
        let extended = VerifiedECURoute(id: "extended", brand: "Example", model: "Prototype",
            requestCANID: 0x18DA10F1, responseCANID: 0x18DAF110, evidence: "synthetic fixture only")
        let capabilities = AdapterCapabilities(supportsCAN: true, supportsExtendedCAN: true,
            supportsISO15765FlowControl: true, receivesCANIdentifiers: true,
            canSelectRequestHeader: true)
        let request = DiagnosticRequest(responseAddress: extended.responseCANID,
            service: 0x22, payload: [0xF1, 0x90])
        let result = try await ReadOnlyELMExchange.execute(request: request,
            route: extended, catalog: VerifiedECURouteCatalog(routes: [extended]),
            adapter: capabilities, now: { 0 }) { command in
                XCTAssertEqual(command, "0322F190")
                return try XCTUnwrap(ELMTransportReply(buffer: "18DAF110 05 62 F1 90 41 42 00 00>"))
            }
        XCTAssertEqual(result, .positive([0xF1, 0x90, 0x41, 0x42]))
    }
}
