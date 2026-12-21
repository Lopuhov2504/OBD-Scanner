import Foundation

public enum ELMConfigurationExecutionError: Error, Equatable {
    case sessionChanged
}

/// Executes local adapter settings through an injected serialized transport.
/// The caller must invalidate/disconnect the affected session after any failure.
/// Successful execution establishes acknowledgements only, not hardware capability.
public enum ELMConfigurationExecutor {
    public static func execute(
        plan: ELMConfigurationPlan,
        sessionIsCurrent: () -> Bool,
        send: (String) async throws -> String,
        invalidate: () -> Void
    ) async throws {
        do {
            for command in plan.commands {
                try Task.checkCancellation()
                guard sessionIsCurrent() else {
                    throw ELMConfigurationExecutionError.sessionChanged
                }
                let body = try await send(command)
                try Task.checkCancellation()
                guard sessionIsCurrent() else {
                    throw ELMConfigurationExecutionError.sessionChanged
                }
                try ELMConfigurationPlan.validateAcknowledgement(body, command: command)
            }
        } catch {
            // Never invalidate a replacement connection.
            if sessionIsCurrent() { invalidate() }
            throw error
        }
    }
}
