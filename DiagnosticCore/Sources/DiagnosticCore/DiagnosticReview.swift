import Foundation

/// Responses after ELM framing has been removed. No empty or truncated
/// response is accepted as evidence that the vehicle has no faults.
public enum DiagnosticReview {
    public enum Failure: Error { case malformed, incompatible }
    public static func codes(mode: UInt8, can: Bool, payloads: [[UInt8]]) throws -> [String] {
        guard [3,7,10].contains(mode), !payloads.isEmpty else { throw Failure.malformed }
        var result = [String]()
        let families = ["P","C","B","U"]
        for bytes in payloads {
            guard bytes.count >= 2, bytes.first == mode + 64 else { throw Failure.malformed }
            let start = can ? 2 : 1
            let count = can ? Int(bytes[1]) : (bytes.count - 1) / 2
            let end = start + count * 2
            guard end <= bytes.count, bytes[end...].allSatisfy({ $0 == 0 }),
                  can || (bytes.count >= 3 && bytes.count % 2 == 1) else { throw Failure.malformed }
            for i in stride(from: start, to: end, by: 2) {
                let hi = bytes[i], lo = bytes[i+1]
                if hi == 0 && lo == 0 {
                    guard !can else { throw Failure.malformed }
                    continue
                }
                let code = families[Int(hi >> 6)] + String(format: "%02X%02X", Int(hi & 63), Int(lo))
                if !result.contains(code) { result.append(code) }
            }
        }
        return result
    }

    public struct Snapshot {
        let vin: String
        let date: Date
        let mil: Bool
        let data: [UInt8:Set<String>]
        public init(vin: String, date: Date, mil: Bool, data: [UInt8:Set<String>]) {
            self.vin = vin
            self.date = date
            self.mil = mil
            self.data = data
        }
    }

    public static func compare(_ before: Snapshot, _ after: Snapshot) throws -> String {
        guard let id = try? VINCatalogLookup.normalizedVIN(before.vin),
              (try? VINCatalogLookup.normalizedVIN(after.vin)) == id,
              Set(id).count > 1, before.date < after.date,
              before.data[3] != nil, after.data[3] != nil else { throw Failure.incompatible }
        let stamp = ISO8601DateFormatter()
        var lines = ["Сравнение OBD-II · один VIN", stamp.string(from: before.date) + " → " + stamp.string(from: after.date),
                     "Check Engine · " + (before.mil ? "вкл." : "выкл.") + " → " + (after.mil ? "вкл." : "выкл.")]
        let modes: [(UInt8,String)] = [(3,"Сохранённые"),(7,"Ожидающие"),(10,"Постоянные")]
        for (mode, title) in modes {
            lines.append("\n" + title)
            guard let a = before.data[mode], let b = after.data[mode] else {
                lines.append("Сравнение недоступно. Нет двух подтверждённых ответов.")
                continue
            }
            func list(_ codes: Set<String>) -> String { codes.isEmpty ? "—" : codes.sorted().joined(separator: ", ") }
            lines.append("Впервые в этой паре · " + list(b.subtracting(a)))
            lines.append("Повторились · " + list(a.intersection(b)))
            lines.append("Не повторились · " + list(a.subtracting(b)))
        }
        lines.append("\nОтсутствие кода в повторном опросе не подтверждает устранение неисправности.")
        return lines.joined(separator: "\n")
    }
}
