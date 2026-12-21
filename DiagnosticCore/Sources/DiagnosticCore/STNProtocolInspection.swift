import Foundation

/// Manufacturer-documented OBDLink/STN protocol presets. These are adapter
/// settings, not an ECU compatibility database. The reported preset and
/// bitrate are not measurements of physical wiring or bus traffic.
/// OBDLink FRPM F, sections 8.6 and 8.7:
/// https://www.scantool.net/scantool/downloads/682/obdlink_frpm_f.pdf
public enum STNProtocolPreset: String, CaseIterable {
    case iso9141 = "23", kwpSlow = "24", kwpFast = "25"
    case hsCAN11_500 = "33", hsCAN29_500 = "34"
    case hsCAN11_250 = "35", hsCAN29_250 = "36"
    case msCAN11_125 = "53", msCAN29_125 = "54"

    public var bitrate: Int {
        switch self {
        case .iso9141, .kwpSlow, .kwpFast: return 10_400
        case .hsCAN11_500, .hsCAN29_500: return 500_000
        case .hsCAN11_250, .hsCAN29_250: return 250_000
        case .msCAN11_125, .msCAN29_125: return 125_000
        }
    }

    public var standardProtocol: ELMProtocol? {
        switch self {
        case .iso9141: return .iso9141
        case .kwpSlow: return .kwpSlow
        case .kwpFast: return .kwpFast
        case .hsCAN11_500: return .can11Bit500
        case .hsCAN29_500: return .can29Bit500
        case .hsCAN11_250: return .can11Bit250
        case .hsCAN29_250: return .can29Bit250
        case .msCAN11_125, .msCAN29_125: return nil
        }
    }
}

/// Read-only vendor inspection on adapters that explicitly report STN/OBDLink.
/// No serial number, calibration, writes, pin changes, or arbitrary ST commands.
public enum STNProtocolInspection {
    public enum Failure: Error, Equatable { case malformedReply, sessionChanged, inconsistentPreset }
    public struct Result: Equatable {
        public let preset: STNProtocolPreset
        public let reportedBitrate: Int
        public var summary: String {
            "STN: профиль \(preset.rawValue), заявленная скорость \(reportedBitrate) бит/с. Физическая шина не подтверждена."
        }
    }

    public static func parse(preset: String, bitrate: String) throws -> Result? {
        func line(_ value: String, command: String) throws -> String {
            guard value.utf8.count <= 256 else { throw Failure.malformedReply }
            var lines = value.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if lines.first?.uppercased() == command { lines.removeFirst() }
            guard lines.count == 1, let first = lines.first else { throw Failure.malformedReply }
            return first
        }
        let code = try line(preset, command: "STPR")
        let baud = try line(bitrate, command: "STPBRR")
        if code == "?" || baud == "?" { return nil }
        guard baud.utf8.allSatisfy({ (48...57).contains($0) }),
              let rate = Int(baud), (1...1_000_000).contains(rate) else { throw Failure.malformedReply }
        guard let selected = STNProtocolPreset(rawValue: code) else { return nil }
        return .init(preset: selected, reportedBitrate: rate)
    }

    public static func run(initial: StandardOBDSessionEvidence,
                           family: ReportedAdapterFamily,
                           sessionIsCurrent: () -> Bool, invalidate: () -> Void,
                           send: (String) async throws -> String) async throws -> Result? {
        guard family == .stn || family == .obdLink else { return nil }
        func checked(_ command: String) async throws -> String {
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
            let reply = try await send(command)
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw Failure.sessionChanged }
            return reply
        }
        let code = try await checked("STPR")
        // A clone may reject a vendor command. Do not retry or infer support.
        if code.trimmingCharacters(in: .whitespacesAndNewlines) == "?" { return nil }
        let baud = try await checked("STPBRR")
        guard let result = try parse(preset: code, bitrate: baud) else { return nil }
        guard result.preset.standardProtocol == initial.observation.selectedProtocol,
              abs(result.reportedBitrate - result.preset.bitrate) <= result.preset.bitrate / 100 else {
            if sessionIsCurrent() { invalidate() }
            throw Failure.inconsistentPreset
        }
        return result
    }
}
