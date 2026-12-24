import Foundation

public enum ReleaseChecks {
    public enum Failure: Error { case invalid, conflicting }

    // Only the explicit, confirmed Mode 04 action can authorize an OBD reset.
    // Profile-supplied strings never grant permission to enter a session or write.
    public static func permits(_ command: String, confirmedClear: Bool = false) -> Bool {
        let fixed: Set<String> = ["ATZ","ATE0","ATL0","ATS0","ATS1","ATH0","ATH1","ATAT1","ATSP0","ATM0",
                                  "ATDPN","ATDP","ATI","STPR","STPBRR","ATCRA","ATCAF1","3E00","03","07","0A",
                                  "0902","0904","0906","090A"]
        if fixed.contains(command) { return true }
        if command == "04" { return confirmedClear }
        if command.hasPrefix("ATTP"), command.utf8.count == 5,
           let last = command.utf8.last { return (49...57).contains(last) }
        if command.hasPrefix("ATSH") || command.hasPrefix("ATCRA") {
            return address(String(command.dropFirst(command.hasPrefix("ATSH") ? 4 : 5)))
        }
        guard command.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) }) else { return false }
        return (command.count == 4 && command.hasPrefix("01")) ||
               (command.count == 6 && command.hasPrefix("02") && command.hasSuffix("00")) ||
               (command.count == 6 && command.hasPrefix("22"))
    }

    public static func address(_ value: String) -> Bool {
        guard value.utf8.count == 3, value.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) }),
              let number = UInt16(value, radix: 16) else { return false }
        return number <= 0x7FF
    }

    public static func vin(_ payloads: [[UInt8]], can: Bool) throws -> String {
        guard !payloads.isEmpty, payloads.count <= 32 else { throw Failure.invalid }
        func validate(_ bytes: [UInt8]) throws -> String {
            guard bytes.count == 17, bytes.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) }),
                  Set(bytes).count > 1 else { throw Failure.invalid }
            return try VINCatalogLookup.normalizedVIN(String(decoding: bytes, as: UTF8.self))
        }
        if can || payloads.allSatisfy({ $0.count == 20 }) {
            let ids = try payloads.map { bytes -> String in
                guard bytes.count == 20, bytes.starts(with: [0x49,2,1]) else { throw Failure.invalid }
                return try validate(Array(bytes.dropFirst(3)))
            }
            guard let first = ids.first, ids.allSatisfy({ $0 == first }) else { throw Failure.conflicting }
            return first
        }
        guard payloads.count == 5 else { throw Failure.invalid }
        var result = [UInt8]()
        for (i, row) in payloads.enumerated() {
            guard row.count == 7, row.starts(with: [0x49,2,UInt8(i+1)]) else { throw Failure.invalid }
            result += row.dropFirst(3)
        }
        guard result.starts(with: [0,0,0]) else { throw Failure.invalid }
        return try validate(Array(result.dropFirst(3)))
    }

    public static func rows(_ body: String, pid: UInt8) throws -> [[UInt8]] {
        try LegacyOBDExchange.decodeStandardHeaderless(body: body, pid: pid)
    }
    public static func single(_ body: String, pid: UInt8) throws -> [UInt8] {
        let values = try rows(body, pid: pid)
        guard let first = values.first, values.allSatisfy({ $0 == first }) else { throw Failure.conflicting }
        return first
    }
    public static func bitmap(_ body: String, pid: UInt8) throws -> [UInt8] {
        guard [0,32,64,96,128].contains(pid) else { throw Failure.invalid }
        let values = try rows(body, pid: pid)
        guard var result = values.first else { throw Failure.invalid }
        for row in values.dropFirst() {
            for i in result.indices { result[i] &= row[i] }
        }
        return result
    }
}
