import Foundation

/// Validates CAN Mode 09 data after ELM framing removal. No response address
/// is inferred, so comparison is between observed value lists, not ECU assignments.
public struct CalibrationRecord: Codable, Equatable {
    public enum Failure: Error { case invalid, differentProtocol }
    public let time: Date
    public let protocolCode: String
    public let groups: [String:[String]]
    private static let labels = ["04":"CAL ID", "06":"CVN", "0A":"Имя блока"]

    public static func decodeCAN(pid: UInt8, responses: [[UInt8]]) throws -> [String] {
        let width: Int
        switch pid {
        case 4: width = 16
        case 6: width = 4
        case 10: width = 20
        default: throw Failure.invalid
        }
        guard !responses.isEmpty else { throw Failure.invalid }
        var result = [String]()
        for row in responses {
            guard row.count >= 3, row[0] == 0x49, row[1] == pid, row[2] > 0,
                  row.count == 3 + Int(row[2]) * width else { throw Failure.invalid }
            for start in stride(from: 3, to: row.count, by: width) {
                let raw = row[start..<start+width]
                if pid == 6 {
                    result.append(raw.map { String(format: "%02X", Int($0)) }.joined())
                } else {
                    let bytes = raw.prefix(while: { $0 != 0 })
                    guard bytes.allSatisfy({ (32...126).contains($0) }),
                          raw.dropFirst(bytes.count).allSatisfy({ $0 == 0 || $0 == 32 }) else { throw Failure.invalid }
                    let value = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                    guard !value.isEmpty else { throw Failure.invalid }
                    result.append(value)
                }
                guard result.count <= 256 else { throw Failure.invalid }
            }
        }
        return result.sorted()
    }

    public init(time: Date, protocolCode: String, groups: [String:[String]]) throws {
        guard ELMProtocol(rawValue: protocolCode)?.isStandardOBDCAN == true,
              time.timeIntervalSinceReferenceDate.isFinite, !groups.isEmpty else { throw Failure.invalid }
        for (key, values) in groups {
            guard Self.labels[key] != nil, (1...256).contains(values.count) else { throw Failure.invalid }
            for v in values {
                guard !v.isEmpty, v.utf8.count <= (key == "04" ? 16 : 20),
                      v.utf8.allSatisfy({ (32...126).contains($0) }),
                      !v.trimmingCharacters(in: .whitespaces).isEmpty else { throw Failure.invalid }
                if key == "06", v.count != 8 || !v.allSatisfy({ $0.isHexDigit }) { throw Failure.invalid }
            }
        }
        self.time = time
        self.protocolCode = protocolCode
        self.groups = groups.mapValues { $0.sorted() }
    }

    public static func restore(_ data: Data) throws -> Self {
        guard data.count <= 65536 else { throw Failure.invalid }
        let row = try JSONDecoder().decode(Self.self, from: data)
        return try Self(time: row.time, protocolCode: row.protocolCode, groups: row.groups)
    }

    public func comparison(with earlier: Self) throws -> String {
        guard earlier.protocolCode == protocolCode else { throw Failure.differentProtocol }
        guard earlier.time < time else { throw Failure.invalid }
        let clock = ISO8601DateFormatter()
        var lines = ["Сравнение OBD-II · " + clock.string(from: earlier.time) + " → " + clock.string(from: time)]
        for key in ["04","06","0A"] {
            let name = Self.labels[key] ?? key
            guard let a = earlier.groups[key], let b = groups[key] else {
                lines.append(name + " · недостаточно данных")
                continue
            }
            if a == b { lines.append(name + " · совпадает") }
            else {
                lines.append(name + " · значения различаются")
                lines.append(a.joined(separator: ", ") + " → " + b.joined(separator: ", "))
            }
        }
        lines.append("Сопоставлены ответы без адресов. Различия могут зависеть от состава ответивших блоков.")
        return lines.joined(separator: "\n")
    }
}
