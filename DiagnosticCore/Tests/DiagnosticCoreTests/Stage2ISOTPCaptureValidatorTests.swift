import Foundation
import XCTest
@testable import DiagnosticCore

final class Stage2ISOTPCaptureValidatorTests: XCTestCase {
    private func validator() throws -> ISOTPCaptureValidator {
        let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "Test", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let plan = try CANAddressingPlan(observation: ELMProtocolObservation(reply: "6"), route: route,
            catalog: VerifiedECURouteCatalog(routes: [route]))
        let timing = try DiagnosticCaptureTiming(startedAt: 0, firstResponseLimit: 1000, interFrameLimit: 1000, totalLimit: 5000)
        return ISOTPCaptureValidator(addressing: plan, timing: timing)
    }
    func testMultiFrameCapture() throws {
        var v = try validator()
        XCTAssertNil(try v.observe(identifier: 0x708, data: [0x10,0x0A,1,2,3,4,5,6], at: 100))
        XCTAssertNil(try v.observe(identifier: 0x700, data: [0x30,0,0], at: 200))
        XCTAssertEqual(try v.observe(identifier: 0x708, data: [0x21,7,8,9,10], at: 300), Array(1...10).map(UInt8.init))
        XCTAssertThrowsError(try v.observe(identifier: 0x708, data: [1,1], at: 400))
    }
    func testRejectsMissingFlowControlAndShortFirstFrame() throws {
        var v = try validator()
        _ = try v.observe(identifier: 0x708, data: [0x10,0x0A,1,2,3,4,5,6], at: 100)
        XCTAssertThrowsError(try v.observe(identifier: 0x708, data: [0x21,7,8,9,10], at: 300))
        var short = try validator()
        XCTAssertThrowsError(try short.observe(identifier: 0x708, data: [0x10,0x0A,1], at: 100))
    }
    func testNetworkObservationCannotCrossSessionOrNetwork() throws {
        let id = UUID()
        let session = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "8"))
        let observation = try CANNetworkObservation(networkID: "fixture", session: session)
        XCTAssertEqual(observation.bitrate, 250_000)
        XCTAssertTrue(observation.matches(networkID: "fixture", session: session))
        XCTAssertFalse(observation.matches(networkID: "other", session: session))
        XCTAssertFalse(observation.matches(networkID: "fixture", session: .init(sessionID: UUID(), observation: session.observation)))
    }
}
