import Foundation

/// Exact, independently documented STN bench configuration. The production
/// application has no such approvals. An ATI name or a successful standard
/// OBD exchange must not be used to construct one automatically.
public struct STNVerifiedBenchProfile: Equatable {
    public let deviceIdentity: String
    public let firmwareIdentity: String
    public let networkID: String
    public let preset: STNProtocolPreset
    public let evidence: String

    public init(deviceIdentity: String, firmwareIdentity: String,
                networkID: String, preset: STNProtocolPreset, evidence: String) throws {
        guard [deviceIdentity, firmwareIdentity, networkID, evidence].allSatisfy({
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else { throw STNNetworkConfiguration.Failure.unverifiedProfile }
        guard preset.standardProtocol?.isStandardOBDCAN == true ||
                preset == .msCAN11_125 || preset == .msCAN29_125 else {
            throw STNNetworkConfiguration.Failure.unsupportedPreset
        }
        self.deviceIdentity = deviceIdentity
        self.firmwareIdentity = firmwareIdentity
        self.networkID = networkID
        self.preset = preset
        self.evidence = evidence
    }
}

/// STN local channel selection through an injected isolated bench connection.
/// No ECU request, pin/relay manipulation, gateway authentication or automatic
/// fallback. STP selects the device's documented physical CAN preset; the
/// selected preset/bitrate are verified by readback, not a physical analyzer.
/// OBDLink FRPM F section 8.6: STPC, STP, STPR, STPBRR.
public enum STNNetworkConfiguration {
    public enum Failure: Error, Equatable {
        case unverifiedProfile, unsupportedPreset, wrongDevice, sessionChanged, readbackMismatch
    }
    public struct Result: Equatable {
        public let profile: STNVerifiedBenchProfile
        public let reported: STNProtocolInspection.Result
        /// This records adapter settings, not live vehicle communication.
        public var physicalCommunicationVerified: Bool { false }
    }

    public static func configure(profile: STNVerifiedBenchProfile?,
                                 deviceIdentity: String, firmwareIdentity: String,
                                 isolatedBench: Bool,
                                 sessionIsCurrent: () -> Bool,
                                 revokeStandardEvidence: () -> Void,
                                 invalidate: () -> Void,
                                 send: (String) async throws -> String) async throws -> Result {
        guard isolatedBench, let profile else { throw Failure.unverifiedProfile }
        guard profile.deviceIdentity == deviceIdentity,
              profile.firmwareIdentity == firmwareIdentity else { throw Failure.wrongDevice }
        func checked(_ command: String) async throws -> String {
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
            let reply = try await send(command)
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
            return reply
        }
        try Task.checkCancellation()
        guard sessionIsCurrent() else { throw Failure.sessionChanged }
        // Old OBD evidence cannot survive a change of physical channel.
        // This callback must revoke protocol/route/live data authority, not
        // change the connection identity used by the serialized bench channel.
        revokeStandardEvidence()
        do {
            for command in ["STPC", "STP" + profile.preset.rawValue] {
                try ELMConfigurationPlan.validateAcknowledgement(try await checked(command), command: command)
            }
            let preset = try await checked("STPR")
            let bitrate = try await checked("STPBRR")
            guard let observed = try STNProtocolInspection.parse(preset: preset, bitrate: bitrate),
                  observed.preset == profile.preset,
                  abs(observed.reportedBitrate - profile.preset.bitrate) <= profile.preset.bitrate / 100 else {
                throw Failure.readbackMismatch
            }
            return .init(profile: profile, reported: observed)
        } catch {
            if sessionIsCurrent() { invalidate() }
            throw error
        }
    }
}
