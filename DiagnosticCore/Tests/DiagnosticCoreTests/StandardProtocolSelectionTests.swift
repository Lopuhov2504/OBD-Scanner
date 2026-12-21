import XCTest
@testable import DiagnosticCore

final class StandardProtocolSelectionTests: XCTestCase {
    func testManualLegacyAndCANSelections() throws {
        for selection in StandardProtocolSelection.allCases where selection != .automatic {
            XCTAssertEqual(selection.configurationCommands, ["ATM0", "ATTP" + selection.rawValue])
            XCTAssertTrue(selection.accepts(try ELMProtocolObservation(reply: selection.rawValue)))
            XCTAssertFalse(selection.accepts(try ELMProtocolObservation(reply: "A" + selection.rawValue)))
        }
    }
    func testNoSilentFallbackOrProprietaryProtocol() throws {
        XCTAssertFalse(StandardProtocolSelection.kwpFast.accepts(try ELMProtocolObservation(reply: "4")))
        XCTAssertFalse(StandardProtocolSelection.can11Bit500.accepts(try ELMProtocolObservation(reply: "7")))
        XCTAssertFalse(StandardProtocolSelection.automatic.accepts(try ELMProtocolObservation(reply: "B")))
        XCTAssertFalse(StandardProtocolSelection.automatic.accepts(try ELMProtocolObservation(reply: "0")))
        XCTAssertTrue(StandardProtocolSelection.automatic.accepts(try ELMProtocolObservation(reply: "A6")))
        XCTAssertEqual(StandardProtocolSelection.automatic.configurationCommands, ["ATSP0"])
    }
}
