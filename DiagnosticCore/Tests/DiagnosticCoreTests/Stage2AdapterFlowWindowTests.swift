import Foundation
import XCTest
@testable import DiagnosticCore

final class Stage2AdapterFlowWindowTests: XCTestCase {
    func testReportedFamiliesRemainUnverifiedAndSessionBound() throws {
        for name in ["ELM327 v1.5", "Vgate iCar", "OBDLink MX+"] {
            let session = StandardOBDSessionEvidence(sessionID: UUID(), observation: try ELMProtocolObservation(reply: "6"))
            let identity = try AdapterIdentityObservation(identityReply: name, protocolReply: "6")
            let probe = try StandardAdapterProbe(identity: identity, initial: session,
                sessionID: session.sessionID, supportedPIDReply: "410080000000")
            let assessment = try AdapterSessionAssessment(probe: probe, session: session)
            XCTAssertTrue(assessment.isCurrent(session: session))
            XCTAssertNil(assessment.advancedCapabilities)
            XCTAssertFalse(assessment.isCurrent(session: .init(sessionID: UUID(), observation: session.observation)))
        }
    }
    func testBlockLimitAndSpacing() throws {
        let control = try ISO15765FlowControlObservation(frame: [0x30, 2, 0xF1])
        var window = ISO15765FlowWindow()
        try window.observeControl(control, at: 0)
        try window.observeConsecutive(at: 100)
        try window.observeConsecutive(at: 200)
        XCTAssertThrowsError(try window.observeConsecutive(at: 300))
        var fast = ISO15765FlowWindow()
        try fast.observeControl(control, at: 0)
        try fast.observeConsecutive(at: 100)
        XCTAssertThrowsError(try fast.observeConsecutive(at: 199))
    }
    func testWaitAndOverflowNeverPermitData() throws {
        var window = ISO15765FlowWindow()
        let wait = try ISO15765FlowControlObservation(frame: [0x31, 0, 0])
        try window.observeControl(wait, at: 0)
        XCTAssertThrowsError(try window.observeConsecutive(at: 1))
        try window.observeControl(wait, at: 2)
        try window.observeControl(wait, at: 3)
        XCTAssertThrowsError(try window.observeControl(wait, at: 4))
        XCTAssertThrowsError(try window.observeControl(ISO15765FlowControlObservation(frame: [0x30, 0, 0]), at: 5))
    }
}
