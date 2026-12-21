import XCTest
@testable import DiagnosticCore

final class ECUProtocolEvidenceTests: XCTestCase {
    func testObservedTransportIsNotFactoryProtocol() throws {
        let report = try StandardECUDiscovery.parseCAN("7E8 06 41 00 80 00 00 00", observation: ELMProtocolObservation(reply: "6"))
        let row = try XCTUnwrap(report.responders.first)
        XCTAssertEqual(ECUProtocolEvidence.observedCAN(protocolCode: "6", responder: row), .can11Bit500)
        XCTAssertNil(ECUProtocolEvidence.observedCAN(protocolCode: "7", responder: row))
        XCTAssertNil(ECUProtocolEvidence.observedCAN(protocolCode: "3", responder: row))
        XCTAssertTrue(ECUProtocolEvidence.summary(protocolCode: "6", responder: row).contains("500"))
    }
}
