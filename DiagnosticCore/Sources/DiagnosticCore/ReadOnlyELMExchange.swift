import Foundation

public enum ReadOnlyELMExchangeError: Error, Equatable {
    case routeNotRegistered
    case unsupportedRequest
    case incompleteResponse
}

/// Executes one read-only UDS DID request on an already configured, independently
/// verified CAN transport. The injected transport owns header setup and serialization.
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
        let command = ([request.service] + request.payload)
            .map { String(format: "%02X", Int($0)) }.joined()
        let reply = try await send(command)
        try Task.checkCancellation()
        let receivedAt = now()
        if !bridge.expire(now: receivedAt).isEmpty { return .timedOut }
        guard let result = try bridge.receiveELMCommandReply(
            reply.completeTranscript, expectedCommand: command, now: receivedAt) else {
            throw ReadOnlyELMExchangeError.incompleteResponse
        }
        return result
    }
}
