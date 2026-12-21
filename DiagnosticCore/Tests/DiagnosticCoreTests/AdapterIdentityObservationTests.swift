import XCTest
@testable import DiagnosticCore

final class AdapterIdentityObservationTests: XCTestCase {
    func testReportedFamilies() throws {
        let fixtures: [(String, ReportedAdapterFamily)] = [
            ("ELM327 v1.5", .elm327),
            ("Vgate iCar Pro", .vgate),
            ("vLinker MC+", .vgate),
            ("OBDLink MX+", .obdLink),
            ("STN1170 v5.0", .stn),
            ("Generic adapter", .unknown)
        ]
        for (identity, expected) in fixtures {
            let observation = try AdapterIdentityObservation(identityReply: identity, protocolReply: "A6")
            XCTAssertEqual(observation.family, expected)
            XCTAssertNil(observation.verifiedAdvancedCapabilities)
        }
    }

    func testEchoAndManualProtocol() throws {
        let observation = try AdapterIdentityObservation(identityReply: "ATI\rOBDLink MX+\r", protocolReply: "7")
        XCTAssertEqual(observation.identity, "OBDLink MX+")
        XCTAssertEqual(observation.protocolObservation.selectedProtocol.identifierBits, 29)
        XCTAssertFalse(observation.protocolObservation.automaticallySelected)
    }

    func testAmbiguousBrands() throws {
        let observation = try AdapterIdentityObservation(identityReply: "Vgate OBDLink", protocolReply: "6")
        XCTAssertEqual(observation.family, .unknown)
        XCTAssertNil(observation.verifiedAdvancedCapabilities)
    }

    func testInvalidIdentities() {
        for value in ["", "ATI", "?", "NO DATA", "OK", "ERROR", "ELM327\rOTHER"] {
            XCTAssertThrowsError(try AdapterIdentityObservation(identityReply: value, protocolReply: "6"))
        }
    }

    func testInvalidProtocol() {
        XCTAssertThrowsError(try AdapterIdentityObservation(identityReply: "ELM327 v2.1", protocolReply: "?"))
    }
}
