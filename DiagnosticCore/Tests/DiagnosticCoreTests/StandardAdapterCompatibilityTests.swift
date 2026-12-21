import Foundation
import XCTest
@testable import DiagnosticCore

final class StandardAdapterCompatibilityTests: XCTestCase {
    func testReportedAdapterFamilyCannotAuthorizeFactoryDiscovery() throws {
        for name in ["ELM327 v1.5", "Vgate iCar", "OBDLink MX+", "STN1170", "Unknown Adapter"] {
            for code in ["6", "7", "3", "4", "5"] {
                let id = UUID()
                let observation = try ELMProtocolObservation(reply: code)
                let initial = StandardOBDSessionEvidence(sessionID: id, observation: observation)
                let identity = try AdapterIdentityObservation(identityReply: name, protocolReply: code)
                let probe = try StandardAdapterProbe(identity: identity, initial: initial,
                    sessionID: id, supportedPIDReply: "410080000000")
                let result = StandardAdapterCompatibility.assess(probe)
                XCTAssertTrue(result.standardExchangeObserved)
                XCTAssertEqual(result.canHeaderDiscoveryCandidate, code == "6" || code == "7")
                XCTAssertFalse(result.factoryDiscoveryVerified)
            }
        }
    }
}
