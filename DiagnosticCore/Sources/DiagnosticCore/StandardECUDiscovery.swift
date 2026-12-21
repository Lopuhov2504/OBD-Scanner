import Foundation

public struct StandardOBDResponder: Equatable, Identifiable, Codable {
    public let identifier: UInt32
    public let identifierBits: Int
    public let supportedPIDs: [UInt8]
    public var id: UInt32 { identifier }
    public var address: String {
        String(format: identifierBits == 11 ? "%03X" : "%08X", identifier)
    }
}

public struct StandardECUDiscoveryReport: Equatable, Codable {
    public let protocolCode: String
    public let responders: [StandardOBDResponder]
    /// Headerless response lines are not a count of distinct ECUs.
    public let headerlessReplyCount: Int?
}

public enum StandardECUDiscoveryProgress: String {
    case checkingProtocol, configuring, reading, retrying, restoring, validating
    public var title: String {
        switch self {
        case .checkingProtocol: return "Проверка протокола"
        case .configuring: return "Настройка формата ответа"
        case .reading: return "Опрос стандартных ECU"
        case .retrying: return "Повторный опрос"
        case .restoring: return "Восстановление настроек"
        case .validating: return "Проверка результата"
        }
    }
}

public enum StandardECUDiscoveryError: Error, Equatable {
    case unsupportedProtocol
    case invalidResponse
    case conflictingResponse
    case sessionChanged
}

/// Standard emissions-related Mode 01 PID 00 only. No address sweep,
/// physical requests, inferred ECU names, factory commands, or writes.
public enum StandardECUDiscovery {
    static func usesHeaderlessReport(_ value: ELMProtocol) -> Bool {
        LegacyOBDExchange.supports(value) || value == .j1850PWM || value == .j1850VPW
    }

    /// Only a complete, unambiguous NO DATA reply permits a repeat.
    static func isExplicitNoData(_ raw: String) -> Bool {
        var lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        if lines.first?.filter({ !$0.isWhitespace }) == "0100" { lines.removeFirst() }
        return lines == ["NO DATA"]
    }

    public static func parseCAN(_ body: String, observation: ELMProtocolObservation) throws -> StandardECUDiscoveryReport {
        guard let bits = observation.selectedProtocol.identifierBits else {
            throw StandardECUDiscoveryError.unsupportedProtocol
        }
        var lines = body.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        if lines.first?.filter({ !$0.isWhitespace }) == "0100" { lines.removeFirst() }
        guard !lines.isEmpty, lines.count <= 256 else { throw StandardECUDiscoveryError.invalidResponse }
        var results: [UInt32: StandardOBDResponder] = [:]
        for line in lines {
            var tokens = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            if bits == 29, tokens.count >= 11, tokens.prefix(4).allSatisfy({ $0.count == 2 }) {
                tokens = [tokens.prefix(4).joined()] + Array(tokens.dropFirst(4))
            }
            guard tokens.first?.count == (bits == 11 ? 3 : 8) else {
                throw StandardECUDiscoveryError.invalidResponse
            }
            let frame = try ELM327CANTextParser.parseLine(tokens.joined(separator: " "))
            let standardAddress = bits == 11
                ? (0x7E8...0x7EF).contains(frame.identifier)
                : (frame.identifier & 0x1FFFFF00) == 0x18DAF100
            guard standardAddress, (7...8).contains(frame.data.count),
                  frame.data[0] == 6, frame.data[1] == 0x41, frame.data[2] == 0 else {
                throw StandardECUDiscoveryError.invalidResponse
            }
            let bitmap = Array(frame.data[3...6])
            let pids = (0..<32).compactMap { offset -> UInt8? in
                let mask = UInt8(1 << (7 - offset % 8))
                return bitmap[offset / 8] & mask != 0 ? UInt8(offset + 1) : nil
            }
            let row = StandardOBDResponder(identifier: frame.identifier, identifierBits: bits, supportedPIDs: pids)
            if let previous = results[frame.identifier], previous != row {
                throw StandardECUDiscoveryError.conflictingResponse
            }
            results[frame.identifier] = row
        }
        return .init(protocolCode: observation.selectedProtocol.rawValue,
            responders: results.values.sorted { $0.identifier < $1.identifier }, headerlessReplyCount: nil)
    }

    /// The caller owns an exclusive, initialized ELM session (ATH0, ATS0).
    /// Any failure after configuration starts requires disconnect/reinitialize.
    public static func run(initial: StandardOBDSessionEvidence,
                           sessionID: UUID,
                           sessionIsCurrent: () -> Bool,
                           send: (String) async throws -> String,
                           invalidate: () -> Void,
                           progress: (StandardECUDiscoveryProgress) -> Void = { _ in }) async throws -> StandardECUDiscoveryReport {
        func checked(_ command: String) async throws -> String {
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw StandardECUDiscoveryError.sessionChanged }
            let response = try await send(command)
            try Task.checkCancellation()
            guard sessionIsCurrent() else { throw StandardECUDiscoveryError.sessionChanged }
            return response
        }
        progress(.checkingProtocol)
        let initialReply = try await checked("ATDPN")
        let observation: ELMProtocolObservation
        do { observation = try ELMProtocolObservation(reply: initialReply) }
        catch {
            if sessionIsCurrent() { invalidate() }
            throw error
        }
        guard initial.isCurrent(sessionID, observation: observation) else {
            if sessionIsCurrent() { invalidate() }
            throw StandardECUDiscoveryError.sessionChanged
        }
        if usesHeaderlessReport(observation.selectedProtocol) {
            progress(.reading)
            let raw = try await checked("0100")
            progress(.validating)
            let rows = try LegacyOBDExchange.decodeStandardHeaderless(body: raw, pid: 0)
            // Headerless standard replies carry no evidence of the selected protocol.
            do {
                let after = try ELMProtocolObservation(reply: await checked("ATDPN"))
                guard initial.isCurrent(sessionID, observation: after) else {
                    throw StandardECUDiscoveryError.sessionChanged
                }
            } catch {
                if sessionIsCurrent() { invalidate() }
                throw error
            }
            return .init(protocolCode: observation.selectedProtocol.rawValue,
                responders: [], headerlessReplyCount: rows.count)
        }
        guard observation.selectedProtocol.isStandardOBDCAN else {
            throw StandardECUDiscoveryError.unsupportedProtocol
        }
        do {
            progress(.configuring)
            for command in ["ATS1", "ATH1"] {
                try ELMConfigurationPlan.validateAcknowledgement(await checked(command), command: command)
            }
            progress(.reading)
            let first = try await checked("0100")
            // Retry only an explicit adapter NO DATA prompt, once. Never retry
            // malformed frames, a lost session, or transport timeouts.
            let raw: String
            if isExplicitNoData(first) {
                progress(.retrying)
                try await Task.sleep(nanoseconds: 250_000_000)
                raw = try await checked("0100")
            } else { raw = first }
            // Restore the exact application's normal headerless format before
            // parsing or exposing results. Never leave standard polling in ATH1.
            progress(.restoring)
            for command in ["ATH0", "ATS0"] {
                try ELMConfigurationPlan.validateAcknowledgement(await checked(command), command: command)
            }
            let after = try ELMProtocolObservation(reply: await checked("ATDPN"))
            guard initial.isCurrent(sessionID, observation: after) else {
                throw StandardECUDiscoveryError.sessionChanged
            }
            progress(.validating)
            return try parseCAN(raw, observation: observation)
        } catch {
            if sessionIsCurrent() { invalidate() }
            throw error
        }
    }
}
