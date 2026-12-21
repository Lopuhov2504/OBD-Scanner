import Foundation
import XCTest
@testable import DiagnosticCore

final class Stage2ExtendedTransportTests: XCTestCase {
    func testFlowControlCapture() throws {
        let cts = try ISO15765FlowControlObservation(frame: [0x30, 8, 0xF3, 0, 0, 0, 0, 0])
        XCTAssertEqual(cts.status, .continueToSend)
        XCTAssertEqual(cts.blockSize, 8)
        XCTAssertEqual(cts.separationMicroseconds, 300)
        XCTAssertEqual(try ISO15765FlowControlObservation(frame: [0x31, 0, 10]).status, .wait)
        XCTAssertEqual(try ISO15765FlowControlObservation(frame: [0x32, 0, 0]).status, .overflow)
        for frame: [UInt8] in [[0x33,0,0], [0x30,0,0x80], [0x30,0], [0x30,0,0,0,0,0,0,0,0]] {
            XCTAssertThrowsError(try ISO15765FlowControlObservation(frame: frame))
        }
    }

    func testInterruptedAndOversizedFramesReset() throws {
        var assembler = ISOTPReassembler()
        XCTAssertNil(try assembler.consume([0x10,0x09,1,2,3,4,5,6]))
        XCTAssertThrowsError(try assembler.consume([0x03,1,2,3]))
        XCTAssertThrowsError(try assembler.consume([0x21,7,8,9]))
        XCTAssertThrowsError(try assembler.consume([0x03,1,2,3,0,0,0,0,0]))
        XCTAssertEqual(try assembler.consume([0x03,1,2,3]), [1,2,3])
    }

    func testFreshProbeAcrossAdapterClaims() throws {
        for (name, code) in [("ELM327 v1.5","3"), ("Vgate iCar","A6"), ("OBDLink MX+","7"), ("STN1170","5")] {
            let identity = try AdapterIdentityObservation(identityReply: name, protocolReply: code)
            let sessionID = UUID()
            let evidence = StandardOBDSessionEvidence(sessionID: sessionID, observation: identity.protocolObservation)
            let probe = try StandardAdapterProbe(identity: identity, initial: evidence, sessionID: sessionID, supportedPIDReply: "4100BE1FA813")
            XCTAssertEqual(probe.responderCount, 1)
            XCTAssertNil(probe.advancedCapabilities)
            XCTAssertThrowsError(try StandardAdapterProbe(identity: identity, initial: evidence,
                sessionID: UUID(), supportedPIDReply: "4100BE1FA813"))
            XCTAssertThrowsError(try StandardAdapterProbe(identity: identity, initial: evidence,
                sessionID: sessionID, supportedPIDReply: "NO DATA"))
        }
    }

    func testReadRejectsWrongDIDAndExtraFrames() async throws {
        let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "X",
            requestCANID: 0x7E0, responseCANID: 0x7E8, evidence: "synthetic")
        let catalog = try VerifiedECURouteCatalog(routes: [route])
        let adapter = AdapterCapabilities(supportsCAN: true, supportsISO15765FlowControl: true,
            receivesCANIdentifiers: true, canSelectRequestHeader: true)
        let request = DiagnosticRequest(responseAddress: 0x7E8, service: 0x22, payload: [0xF1,0x90])
        for reply in ["7E8 03 62 F1 91>", "7E8 03 62 F1 90\r7E8 03 62 F1 90>"] {
            do {
                _ = try await ReadOnlyELMExchange.execute(request: request, route: route,
                    catalog: catalog, adapter: adapter, now: { 0 }) { _ in
                    try XCTUnwrap(ELMTransportReply(buffer: reply))
                }
                XCTFail("Ambiguous reply accepted")
            } catch {
                XCTAssertTrue(error is ReadOnlyELMExchangeError || error is BridgeError)
            }
        }
    }
}
