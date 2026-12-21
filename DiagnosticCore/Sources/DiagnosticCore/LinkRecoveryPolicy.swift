import Foundation

public enum LinkRecoveryPolicy {
    public static func permits(optedIn: Bool, connected: Bool, busy: Bool,
                               commandPending: Bool, liveRunning: Bool) -> Bool {
        optedIn && connected && !busy && !commandPending && !liveRunning
    }
}
