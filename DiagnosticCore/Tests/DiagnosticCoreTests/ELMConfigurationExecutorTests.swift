import XCTest
@testable import DiagnosticCore

final class ELMConfigurationExecutorTests: XCTestCase {
    private func plan() throws -> ELMConfigurationPlan {
        let route = VerifiedECURoute(id: "fixture", brand: "Example", model: "Prototype",
            requestCANID: 0x7E0, responseCANID: 0x7E8, evidence: "synthetic fixture only")
        return try ELMConfigurationPlan(observation: ELMProtocolObservation(reply: "6"),
            route: route, catalog: VerifiedECURouteCatalog(routes: [route]),
            adapter: AdapterCapabilities(supportsCAN: true, supportsISO15765FlowControl: true,
                receivesCANIdentifiers: true, canSelectRequestHeader: true))
    }

    func testSequentialAcknowledgements() async throws {
        let configuration = try plan()
        var sent: [String] = []
        var invalidated = false
        try await ELMConfigurationExecutor.execute(plan: configuration,
            sessionIsCurrent: { true }, send: { command in
                sent.append(command)
                return "OK"
            }, invalidate: { invalidated = true })
        XCTAssertEqual(sent, configuration.commands)
        XCTAssertFalse(invalidated)
    }

    func testFailureStopsAndInvalidates() async throws {
        var sent: [String] = []
        var invalidated = false
        do {
            try await ELMConfigurationExecutor.execute(plan: plan(),
                sessionIsCurrent: { true }, send: { command in
                    sent.append(command)
                    return sent.count == 2 ? "?" : "OK"
                }, invalidate: { invalidated = true })
            XCTFail("Expected failure")
        } catch {
            XCTAssertEqual(error as? ELMConfigurationError, .invalidAcknowledgement)
        }
        XCTAssertEqual(sent.count, 2)
        XCTAssertTrue(invalidated)
    }

    func testReplacementSessionNotInvalidated() async throws {
        var current = true
        var sent = 0
        var invalidated = false
        do {
            try await ELMConfigurationExecutor.execute(plan: plan(),
                sessionIsCurrent: { current }, send: { _ in
                    sent += 1
                    current = false
                    return "OK"
                }, invalidate: { invalidated = true })
            XCTFail("Expected session change")
        } catch {
            XCTAssertEqual(error as? ELMConfigurationExecutionError, .sessionChanged)
        }
        XCTAssertEqual(sent, 1)
        XCTAssertFalse(invalidated)
    }
}
