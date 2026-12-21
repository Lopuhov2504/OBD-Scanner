import XCTest
@testable import DiagnosticCore

final class ISOTPReceiveControllerTests: XCTestCase {
    private func receiver(blockSize: UInt8 = 1, maximumPayload: Int = 4095) throws -> ISOTPReceiveController {
        let route = VerifiedECURoute(id: "bench", brand: "Fixture", model: "Bench", requestCANID: 0x700, responseCANID: 0x708, evidence: "synthetic")
        let plan = try CANAddressingPlan(observation: ELMProtocolObservation(reply: "6"), route: route,
            catalog: VerifiedECURouteCatalog(routes: [route]))
        let timing = try DiagnosticCaptureTiming(startedAt: 0, firstResponseLimit: 1000, interFrameLimit: 1000, totalLimit: 5000)
        return try ISOTPReceiveController(addressing: plan, timing: timing, blockSize: blockSize,
            separationCode: 0xF1, maximumPayload: maximumPayload)
    }

    func testFlowControlEachBlockAndComplete() throws {
        var receiver = try receiver()
        let fc = CANTextFrame(identifier: 0x700, data: [0x30,1,0xF1])
        XCTAssertEqual(try receiver.receive(.init(identifier: 0x708, data: [0x10,0x0F,1,2,3,4,5,6]), at: 100), .sendFlowControl(fc))
        try receiver.confirmFlowControl(fc, at: 200)
        XCTAssertEqual(try receiver.receive(.init(identifier: 0x708, data: [0x21,7,8,9,10,11,12,13]), at: 300), .sendFlowControl(fc))
        try receiver.confirmFlowControl(fc, at: 350)
        XCTAssertEqual(try receiver.receive(.init(identifier: 0x708, data: [0x22,14,15]), at: 400), .complete((1...15).map { UInt8($0) }))
        try receiver.finish()
    }
    func testCannotContinueWithoutConfirmedFlowControl() throws {
        var receiver = try receiver()
        _ = try receiver.receive(.init(identifier: 0x708, data: [0x10,0x0A,1,2,3,4,5,6]), at: 100)
        XCTAssertThrowsError(try receiver.receive(.init(identifier: 0x708, data: [0x21,7,8,9,10]), at: 200)) {
            XCTAssertEqual($0 as? ISOTPReceiveController.Failure, .missingFlowControlConfirmation)
        }
        XCTAssertThrowsError(try receiver.finish())
    }
    func testOversizedResponseAndWrongAddressRejected() throws {
        var limited = try receiver(maximumPayload: 8)
        XCTAssertThrowsError(try limited.receive(.init(identifier: 0x708, data: [0x10,0x0A,1,2,3,4,5,6]), at: 100))
        var wrong = try receiver()
        XCTAssertThrowsError(try wrong.receive(.init(identifier: 0x709, data: [1,0x41]), at: 100))
    }
    func testSingleFrameDoesNotRequireFlowControl() throws {
        var receiver = try receiver()
        XCTAssertEqual(try receiver.receive(.init(identifier: 0x708, data: [1,0x41]), at: 100), .complete([0x41]))
        try receiver.finish()
    }
}
