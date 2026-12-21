import XCTest
@testable import DiagnosticCore

final class KWPAddressedReadExchangeTests: XCTestCase {
    private func route() throws -> KWPIdentificationRoute {
        try .init(ecuAddress: 0x10, testerAddress: 0xF1, protocolValue: .kwpFast,
                  identifier: 0x80, replyFormat: .echoedIdentifier, evidence: "synthetic fixture only")
    }
    private func response(_ payload: [UInt8], source: UInt8 = 0x10) -> [UInt8] {
        let bytes = [UInt8(0x80 | payload.count), 0xF1, source] + payload
        return bytes + [bytes.reduce(UInt8(0)) { $0 &+ $1 }]
    }
    func testPhysicalRequestAndReply() async throws {
        let r = try route()
        let result = try await KWPAddressedReadExchange.execute(route: r, approvedRoute: r,
            isolatedBench: true, initializedProtocol: .kwpFast, sessionIsCurrent: { true },
            now: { 0 }, timeout: 1, invalidate: { XCTFail() }) { request in
                XCTAssertEqual(Array(request.dropLast()), [0x82,0x10,0xF1,0x1A,0x80])
                XCTAssertEqual(request.last, request.dropLast().reduce(UInt8(0)) { $0 &+ $1 })
                return self.response([0x5A,0x80,0x41])
            }
        XCTAssertEqual(result, .positive([0x41]))
    }
    func testNoTrafficWithoutApprovedRoute() async throws {
        let r = try route()
        do {
            _ = try await KWPAddressedReadExchange.execute(route: r, approvedRoute: nil,
                isolatedBench: true, initializedProtocol: .kwpFast, sessionIsCurrent: { true },
                now: { 0 }, timeout: 1, invalidate: { XCTFail() }) { _ in
                    XCTFail("unapproved traffic")
                    return []
                }
            XCTFail("expected refusal")
        } catch { XCTAssertEqual(error as? KWPAddressedReadExchange.Failure, .unverifiedTransport) }
    }
    func testWrongAddressIdentifierAndChecksum() throws {
        let r = try route()
        XCTAssertThrowsError(try KWPAddressedReadExchange.decode(frame: response([0x5A,0x81,0x41]), route: r))
        XCTAssertThrowsError(try KWPAddressedReadExchange.decode(frame: response([0x5A,0x80,0x41], source: 0x11), route: r))
        var bad = response([0x5A,0x80,0x41])
        bad[bad.count - 1] ^= 1
        XCTAssertThrowsError(try KWPAddressedReadExchange.decode(frame: bad, route: r))
        XCTAssertEqual(try KWPAddressedReadExchange.decode(frame: response([0x7F,0x1A,0x31]), route: r), .negative(0x31))
    }
}
