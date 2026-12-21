import Foundation

public enum ReadOnlyELMExchangeError: Error, Equatable {
    case routeNotRegistered
    case unsupportedRequest
    case incompleteResponse
    case mismatchedDID
}

/// Executes one read-only UDS DID request on an already configured, independently
/// verified raw CAN transport (CAF0). The injected transport owns header setup,
/// serialization and independently verified receive-side flow control.
/// No arbitrary commands, adapter configuration or write services are exposed here.
public enum ReadOnlyELMExchange {
    public static func execute(
        request: DiagnosticRequest,
        route: VerifiedECURoute,
        catalog: VerifiedECURouteCatalog,
        adapter: AdapterCapabilities?,
        now: () -> TimeInterval,
        send: (String) async throws -> ELMTransportReply
    ) async throws -> RequestResult {
        guard catalog.routes.contains(route) else {
            throw ReadOnlyELMExchangeError.routeNotRegistered
        }
        guard request.service == 0x22, request.payload.count == 2,
              request.timeoutSeconds.isFinite, request.timeoutSeconds > 0,
              request.timeoutSeconds <= 10 else {
            throw ReadOnlyELMExchangeError.unsupportedRequest
        }
        var bridge = ReadOnlyELMResponseBridge()
        try bridge.begin(request: request, route: route, adapter: adapter, now: now())
        defer { bridge.cancel() }
        try Task.checkCancellation()
        // Classic ISO-TP single frame, normal addressing: PCI length + UDS bytes.
        // No padding is assumed; adapter-specific padding requires hardware evidence.
        let command = ([UInt8(1 + request.payload.count), request.service] + request.payload)
            .map { String(format: "%02X", Int($0)) }.joined()
        let reply = try await send(command)
        try Task.checkCancellation()
        let receivedAt = now()
        if !bridge.expire(now: receivedAt).isEmpty { return .timedOut }
        guard let result = try bridge.receiveELMCommandReply(
            reply.completeTranscript, expectedCommand: command, now: receivedAt) else {
            throw ReadOnlyELMExchangeError.incompleteResponse
        }
        if case .positive(let bytes) = result, !bytes.starts(with: request.payload) {
            throw ReadOnlyELMExchangeError.mismatchedDID
        }
        return result
    }
}
