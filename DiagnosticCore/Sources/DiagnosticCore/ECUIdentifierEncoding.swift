import Foundation

/// Encoding must be selected by the documented specification, not guessed from bytes.
public enum ECUIdentifierEncoding: Equatable {
    case ascii
    case asciiWithTrailingPadding(UInt8)
    case hexadecimal

    public func decode(_ raw: [UInt8]) throws -> String {
        guard (1...128).contains(raw.count) else { throw ECUIdentificationError.invalidIdentifier }
        if self == .hexadecimal {
            return raw.map { String(format: "%02X", Int($0)) }.joined()
        }
        var bytes = raw
        if case .asciiWithTrailingPadding(let padding) = self {
            guard padding == 0 || padding == 0xFF || padding == 32 else {
                throw ECUIdentificationError.invalidIdentifier
            }
            while bytes.last == padding { bytes.removeLast() }
        }
        guard !bytes.isEmpty, bytes.allSatisfy({ (32...126).contains($0) }),
              let string = String(bytes: bytes, encoding: .ascii) else {
            throw ECUIdentificationError.invalidIdentifier
        }
        let value = string.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { throw ECUIdentificationError.invalidIdentifier }
        return value
    }
}
