import Foundation

/// A snapshot of standard emissions-related responses. Does not assign an OEM module name.
public struct ResponderDiagnostics {
    public enum Failure: Error { case changed, unsupported, malformed, missing }
    public struct Row: Identifiable {
        public let id: String
        public let status: UInt8?
        public let codes: [UInt8: [String]]
        public var warning: Bool {
            guard let status, let stored = codes[3] else { return true }
            return Int(status & 127) != stored.count
        }
        public var lines: [String] {
            var output: [String] = []
            if let status {
                output.append("Check Engine " + (status & 128 != 0 ? "вкл." : "выкл.") + " · заявлено кодов \(status & 127)")
            } else { output.append("Статус Check Engine не получен") }
            let labels: [(UInt8, String)] = [(3, "Сохранённые"), (7, "Ожидающие"), (10, "Постоянные")]
            for (mode, label) in labels {
                let value = codes[mode].map { $0.isEmpty ? "0" : $0.joined(separator: ", ") }
                output.append(label + " · " + (value ?? "нет ответа"))
            }
            if warning { output.append("Количество сохранённых кодов не подтверждено. Повторите опрос.") }
            return output
        }
    }

    public let session: UUID
    public let protocolCode: String
    public let date: Date
    public let rows: [Row]
    public let rejected: [String]
    public var report: String {
        var lines = ["OBD Scanner · CAN · ELM " + protocolCode, ISO8601DateFormatter().string(from: date)]
        if !rejected.isEmpty { lines.append("Ответы отклонены · " + rejected.joined(separator: ", ")) }
        for row in rows {
            lines.append("\nCAN " + row.id)
            lines += row.lines
        }
        lines.append("\nТолько стандартные ответы OBD-II. Назначение блоков не определялось. Отсутствие ответа не означает отсутствие ошибок.")
        return lines.joined(separator: "\n")
    }

    // Classic CAN, normal addressing. ELM handles flow control. Reject gaps,
    // extra frames and duplicate messages before using any part of a reply.
    static func assemble(_ frames: [[UInt8]]) throws -> [UInt8] {
        guard let first = frames.first, let pci = first.first,
              frames.allSatisfy({ (1...8).contains($0.count) }) else { throw Failure.malformed }
        if pci < 16 {
            guard frames.count == 1, (1...7).contains(pci), Int(pci) < first.count else { throw Failure.malformed }
            return Array(first.dropFirst().prefix(Int(pci)))
        }
        guard pci >> 4 == 1, first.count == 8 else { throw Failure.malformed }
        let count = Int(pci & 15) * 256 + Int(first[1])
        guard (8...512).contains(count) else { throw Failure.malformed }
        var result = Array(first.dropFirst(2))
        for (index, frame) in frames.dropFirst().enumerated() {
            let needed = min(7, count - result.count)
            guard needed > 0, frame[0] == (0x20 | UInt8((index + 1) % 16)),
                  frame.count >= 1 + needed else { throw Failure.malformed }
            result += frame.dropFirst().prefix(needed)
        }
        guard result.count == count else { throw Failure.malformed }
        return result
    }

    static func decode(_ raw: String, command: String, bits: Int) throws -> [String: [UInt8]] {
        guard raw.utf8.count <= 65536, bits == 11 || bits == 29 else { throw Failure.malformed }
        var lines = raw.components(separatedBy: .newlines).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        }.filter { !$0.isEmpty }
        if lines.first?.filter({ !$0.isWhitespace }) == command { lines.removeFirst() }
        if lines == ["NO DATA"] { return [:] }
        guard !lines.isEmpty, lines.count <= 1024 else { throw Failure.malformed }
        var groups = [String: [[UInt8]]]()
        for line in lines {
            var tokens = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            if bits == 29, tokens.count >= 5, tokens.prefix(4).allSatisfy({ $0.count == 2 }) {
                tokens = [tokens.prefix(4).joined()] + Array(tokens.dropFirst(4))
            }
            guard let id = tokens.first, id.count == (bits == 11 ? 3 : 8),
                  tokens.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) } })
                  else { throw Failure.malformed }
            let frame = try ELM327CANTextParser.parseLine(tokens.joined(separator: " "))
            let valid = bits == 11 ? (0x7E8...0x7EF).contains(frame.identifier)
                                   : (frame.identifier & 0x1FFFFF00) == 0x18DAF100
            guard valid else { throw Failure.malformed }
            groups[id, default: []].append(frame.data)
        }
        return try groups.mapValues { try assemble($0) }
    }

    public static func capture(initial: StandardOBDSessionEvidence,
                               current: () -> Bool, invalidate: () -> Void,
                               send: (String) async throws -> String) async throws -> Self {
        let proto = initial.observation.selectedProtocol
        guard proto.isStandardOBDCAN, let bits = proto.identifierBits else { throw Failure.unsupported }
        func request(_ text: String) async throws -> String {
            try Task.checkCancellation()
            guard current() else { throw Failure.changed }
            let raw = try await send(text)
            try Task.checkCancellation()
            guard current() else { throw Failure.changed }
            return raw
        }
        func verify() async throws {
            let observed = try ELMProtocolObservation(reply: await request("ATDPN"))
            guard initial.isCurrent(initial.sessionID, observation: observed) else { throw Failure.changed }
        }
        var replies = [(String, String)]()
        do {
            try await verify()
            for cmd in ["ATS1", "ATH1"] {
                try ELMConfigurationPlan.validateAcknowledgement(await request(cmd), command: cmd)
            }
            for cmd in ["0101", "03", "07", "0A"] {
                replies.append((cmd, try await request(cmd)))
            }
            for cmd in ["ATH0", "ATS0"] {
                try ELMConfigurationPlan.validateAcknowledgement(await request(cmd), command: cmd)
            }
            try await verify()
        } catch {
            if current() { invalidate() }
            throw error
        }
        var statuses = [String: UInt8]()
        var results = [String: [UInt8: [String]]]()
        var rejected = [String]()
        for (cmd, reply) in replies {
            do {
                let payloads = try decode(reply, command: cmd, bits: bits)
                if cmd == "0101" {
                    statuses = try payloads.mapValues { bytes in
                        guard bytes.count == 6, bytes.starts(with: [0x41, 1]) else { throw Failure.malformed }
                        return bytes[2]
                    }
                } else if let mode = UInt8(cmd, radix: 16) {
                    let parsed = try payloads.mapValues { bytes -> [String] in
                        guard bytes.count >= 2, bytes.count == 2 + 2 * Int(bytes[1]) else { throw Failure.malformed }
                        let codes = try DiagnosticReview.codes(mode: mode, can: true, payloads: [bytes])
                        guard codes.count == Int(bytes[1]) else { throw Failure.malformed }
                        return codes
                    }
                    for (id, value) in parsed { results[id, default: [:]][mode] = value }
                }
            } catch { rejected.append(cmd) }
        }
        let ids = Set(statuses.keys).union(results.keys).sorted()
        guard !ids.isEmpty else { throw Failure.missing }
        let rows = ids.map { Row(id: $0, status: statuses[$0], codes: results[$0] ?? [:]) }
        return Self(session: initial.sessionID, protocolCode: proto.rawValue, date: Date(), rows: rows, rejected: rejected)
    }
}
