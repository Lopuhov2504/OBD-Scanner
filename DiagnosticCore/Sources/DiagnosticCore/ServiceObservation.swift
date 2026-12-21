import Foundation

/// Standard Mode 01 observations only. Never infers a module or authorizes a procedure.
public struct ServiceObservation {
    public enum Failure: Error { case changed, unsupported, ambiguous, missing }
    public let session: UUID
    public let protocolCode: String
    public let time: Date
    public let values: [UInt8: Double]
    public let unavailable: [UInt8]
    public let restrictedToCommonSupport: Bool

    private static let fields: [(UInt8,String,String)] = [
        (1,"Check Engine (0 выкл., 1 вкл.)",""), (5,"Охлаждающая жидкость","°C"),
        (12,"Обороты","об/мин"), (13,"Скорость","км/ч"), (17,"Дроссель","%"),
        (66,"Напряжение модуля","В")]
    private static func value(_ pid: UInt8, _ bytes: [UInt8]) throws -> Double {
        switch pid {
        case 1: return (bytes[0] & 128) == 0 ? 0 : 1
        case 5: return Double(bytes[0]) - 40
        case 12: return Double(Int(bytes[0])*256 + Int(bytes[1])) / 4
        case 13: return Double(bytes[0])
        case 17: return Double(bytes[0])*100/255
        case 66: return Double(Int(bytes[0])*256 + Int(bytes[1])) / 1000
        default: throw Failure.unsupported
        }
    }

    public static func capture(initial: StandardOBDSessionEvidence, current: () -> Bool,
                               invalidate: () -> Void, send: (String) async throws -> String) async throws -> Self {
        let proto = initial.observation.selectedProtocol
        guard proto.isStandardOBDCAN || StandardECUDiscovery.usesHeaderlessReport(proto) else { throw Failure.unsupported }
        func request(_ command: String) async throws -> String {
            try Task.checkCancellation()
            guard current() else { throw Failure.changed }
            let raw = try await send(command)
            try Task.checkCancellation()
            guard current() else { throw Failure.changed }
            return raw
        }
        func check() async throws {
            let raw = try await request("ATDPN")
            guard let actual = try? ELMProtocolObservation(reply: raw), actual.selectedProtocol == proto else {
                if current() { invalidate() }
                throw Failure.changed
            }
        }
        var restricted = false
        func read(_ pid: UInt8) async throws -> [UInt8] {
            let raw = try await request(String(format: "01%02X", Int(pid)))
            let rows = try LegacyOBDExchange.decodeStandardHeaderless(body: raw, pid: pid)
            guard let first = rows.first else { throw Failure.missing }
            if !rows.allSatisfy({ $0 == first }) {
                // A bitmap can be intersected without assigning an address.
                // Conflicting measurements must never be merged or averaged.
                guard pid == 0 || pid == 32 || pid == 64 else { throw Failure.ambiguous }
                restricted = true
                var common = first
                for row in rows.dropFirst() {
                    guard row.count == common.count else { throw Failure.ambiguous }
                    for i in common.indices { common[i] &= row[i] }
                }
                return common
            }
            return first
        }
        try await check()
        var values = [UInt8:Double]()
        var unavailable = [UInt8]()
        for base: UInt8 in [0,32,64] {
            let bitmap: [UInt8]
            do { bitmap = try await read(base) }
            catch LegacyOBDExchangeError.noData where base != 0 { break }
            catch Failure.ambiguous where base != 0 { break }
            for (pid,_,_) in fields where pid > base && Int(pid) <= Int(base)+32 {
                let offset = Int(pid - base) - 1
                guard bitmap[offset/8] & (0x80 >> (offset%8)) != 0 else { continue }
                do { values[pid] = try value(pid, await read(pid)) }
                catch LegacyOBDExchangeError.noData { unavailable.append(pid) }
                catch Failure.ambiguous { unavailable.append(pid) }
            }
            if bitmap[3] & 1 == 0 { break }
        }
        try await check()
        guard !values.isEmpty else { throw Failure.missing }
        return Self(session: initial.sessionID, protocolCode: proto.rawValue, time: Date(),
                    values: values, unavailable: unavailable, restrictedToCommonSupport: restricted)
    }

    public func text(previous: Self? = nil) throws -> String {
        if let previous, previous.session != session || previous.protocolCode != protocolCode {
            throw Failure.changed
        }
        var rows = ["OBD-II · " + protocolCode + " · " + ISO8601DateFormatter().string(from: time)]
        if let previous { rows.append("Первый замер · " + ISO8601DateFormatter().string(from: previous.time)) }
        for (pid,name,unit) in Self.fields {
            func format(_ n: Double?) -> String {
                guard let n else { return "нет данных" }
                return String(format: pid == 66 ? "%.3f" : (pid == 17 || pid == 12 ? "%.2f" : "%.0f"), n) + " " + unit
            }
            let first = previous.map { format($0.values[pid]) + " → " } ?? ""
            rows.append(name + " · " + first + format(values[pid]))
        }
        if restrictedToCommonSupport || previous?.restrictedToCommonSupport == true {
            rows.append("Получены разные маски PID. Опрос ограничен общими параметрами ответивших блоков.")
        }
        if !unavailable.isEmpty { rows.append("Нет однозначного ответа: " + unavailable.map { String(format: "%02X", Int($0)) }.joined(separator: ", ")) }
        rows.append("Стандартные параметры. Состояние конкретного ЭБУ и результат процедуры не определены.")
        return rows.joined(separator: "\n")
    }
}

/// Compares two user-supplied payloads locally, without constructing write commands.
public struct ConfigurationDifference {
    public enum Failure: Error { case invalid, length }
    public let count: Int
    public let changed: [Int]
    public init(before: String, after: String) throws {
        func parse(_ raw: String) throws -> [UInt8] {
            guard raw.utf8.count <= 16384 else { throw Failure.invalid }
            let hex = raw.utf8.filter { ![9,10,13,32].contains($0) }
            guard !hex.isEmpty, hex.count <= 8192, hex.count % 2 == 0,
                  hex.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { throw Failure.invalid }
            return try stride(from: 0, to: hex.count, by: 2).map { i in
                guard let n = UInt8(String(decoding: hex[i...i+1], as: UTF8.self), radix: 16) else { throw Failure.invalid }
                return n
            }
        }
        let a = try parse(before), b = try parse(after)
        guard a.count == b.count else { throw Failure.length }
        count = a.count
        changed = a.indices.filter { a[$0] != b[$0] }
    }

    public var text: String {
        let header = "Изменено байтов: \(changed.count) из \(count)."
        guard !changed.isEmpty else { return header + " Данные совпадают." }
        return header + "\nСмещения от нуля: " + changed.map { String($0) }.joined(separator: ", ")
    }
}
