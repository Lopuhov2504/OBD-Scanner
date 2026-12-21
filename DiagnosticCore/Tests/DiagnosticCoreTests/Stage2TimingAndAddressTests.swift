import Foundation
import XCTest
@testable import DiagnosticCore

final class Stage2TimingAndAddressTests: XCTestCase {
    func testCaptureTimingBoundaries() throws {
        var clock = try DiagnosticCaptureTiming(startedAt: 100, firstResponseLimit: 50, interFrameLimit: 20, totalLimit: 100)
        try clock.observeFrame(at: 150, final: false)
        try clock.observeFrame(at: 170, final: false)
        XCTAssertThrowsError(try clock.observeFrame(at: 191, final: false)) {
            XCTAssertEqual($0 as? DiagnosticCaptureTiming.Failure, .interFrameTimeout)
        }
        XCTAssertThrowsError(try clock.observeFrame(at: 192, final: true))
        var complete = try DiagnosticCaptureTiming(startedAt: 0, firstResponseLimit: 10, interFrameLimit: 10, totalLimit: 20)
        try complete.observeFrame(at: 10, final: true)
        XCTAssertThrowsError(try complete.observeFrame(at: 11, final: true))
    }
    func testLegacyCaptureChecksumsAndAddresses() throws {
        let header: [UInt8] = [0x48, 0x6B, 0x10]
        let payload: [UInt8] = [0x41, 0x0C, 0x12, 0x34]
        let bytes = header + payload
        let frame = bytes + [bytes.reduce(UInt8(0)) { $0 &+ $1 }]
        XCTAssertEqual(try ISO9141CaptureDecoder.payload(frame: frame, expectedHeader: header, expectedPayloadLength: 4), payload)
        XCTAssertThrowsError(try ISO9141CaptureDecoder.payload(frame: bytes + [0], expectedHeader: header, expectedPayloadLength: 4))
        let kwp: [UInt8] = [0x84, 0xF1, 0x10] + payload
        let kframe = kwp + [kwp.reduce(UInt8(0)) { $0 &+ $1 }]
        XCTAssertEqual(try KWPCaptureDecoder.payload(frame: kframe, expectedTarget: 0xF1, expectedSource: 0x10), payload)
        XCTAssertThrowsError(try KWPCaptureDecoder.payload(frame: kframe, expectedTarget: 0xF1, expectedSource: 0x11))
    }
    func testExactNetworkAndSession() throws {
        let scope = VehicleDiagnosticScope(brand: "Fixture", model: "Test", generation: "A", modelYear: 2020, engine: "Test")
        let route = VerifiedECURoute(id: "fixture", brand: "Fixture", model: "Test", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let record = ECURouteEvidenceRecord(id: "fixture", scope: scope, family: .engine, route: route,
            protocolValue: .can11Bit500, market: "A", transmission: "T", network: "N", source: "synthetic")
        let routes = try ECURouteEvidenceIndex(records: [record])
        let network = ECUNetworkReference(id: "N", scope: scope, market: "A", transmission: "T",
            name: "Fixture", access: .additionalNetwork, source: "synthetic")
        let networks = try ECUNetworkInventory(entries: [network])
        let id = UUID()
        let session = StandardOBDSessionEvidence(sessionID: id, observation: try ELMProtocolObservation(reply: "6"))
        let plan = try ScopedDiagnosticAddressing.plan(recordID: "fixture", scope: scope, market: "A", transmission: "T",
            networkID: "N", session: session, currentSessionID: id, routes: routes, networks: networks)
        XCTAssertEqual(plan.requestHeader, "700")
        XCTAssertThrowsError(try ScopedDiagnosticAddressing.plan(recordID: "fixture", scope: scope, market: "A", transmission: "T",
            networkID: "N", session: session, currentSessionID: UUID(), routes: routes, networks: networks))
        XCTAssertThrowsError(try ScopedDiagnosticAddressing.plan(recordID: "fixture", scope: scope, market: "A", transmission: "T",
            networkID: "N", session: session, currentSessionID: id, routes: .production, networks: .production))
    }
    func testProbeCannotBeReboundToReplacementSession() throws {
        let observation = try ELMProtocolObservation(reply: "6")
        let first = StandardOBDSessionEvidence(sessionID: UUID(), observation: observation)
        let second = StandardOBDSessionEvidence(sessionID: UUID(), observation: observation)
        let probe = try StandardAdapterProbe(identity: AdapterIdentityObservation(identityReply: "ELM327", protocolReply: "6"),
            initial: first, sessionID: first.sessionID, supportedPIDReply: "410080000000")
        XCTAssertThrowsError(try AdapterSessionAssessment(probe: probe, session: second))
    }
}
