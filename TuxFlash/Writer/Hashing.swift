import CryptoKit
import Foundation

/// Incremental SHA-256 (CryptoKit) with lowercase-hex output.
struct SHA256Stream {
    private var hasher = SHA256()

    mutating func update(_ bytes: UnsafeRawBufferPointer) {
        hasher.update(bufferPointer: bytes)
    }

    mutating func update(_ data: Data) {
        hasher.update(data: data)
    }

    func finalizeHex() -> String {
        hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

enum Hashing {
    /// Normalizes a pasted checksum: trims, lowercases, strips a trailing `  filename`.
    /// Returns nil unless it is exactly 64 hex digits.
    static func normalizeSHA256(_ text: String) -> String? {
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace).first.map(String.init)?.lowercased() ?? ""
        guard token.count == 64, token.allSatisfy(\.isHexDigit) else { return nil }
        return token
    }
}
