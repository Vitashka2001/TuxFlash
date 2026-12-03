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
    static let blockSize = 4 * 1024 * 1024

    /// SHA-256 of a whole file, read in blocks; `progress` gets cumulative bytes. Blocking.
    static func sha256(of url: URL, cancel: CancelToken, progress: (Int64) -> Void) throws -> String {
        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else {
            throw OperationError.imageRead("\(url.lastPathComponent): \(String(cString: strerror(errno)))")
        }
        defer { close(fd) }
        _ = fcntl(fd, F_NOCACHE, 1)

        let buffer = try AlignedBuffer(size: blockSize)
        var hash = SHA256Stream()
        var total: Int64 = 0
        while true {
            if cancel.isCancelled { throw OperationError.cancelled }
            let n = read(fd, buffer.pointer, blockSize)
            if n < 0 {
                if errno == EINTR { continue }
                throw OperationError.imageRead("\(url.lastPathComponent): \(String(cString: strerror(errno)))")
            }
            if n == 0 { break }
            hash.update(UnsafeRawBufferPointer(start: buffer.pointer, count: n))
            total += Int64(n)
            progress(total)
        }
        return hash.finalizeHex()
    }

    /// Normalizes a pasted checksum: trims, lowercases, strips a trailing `  filename`.
    /// Returns nil unless it is exactly 64 hex digits.
    static func normalizeSHA256(_ text: String) -> String? {
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace).first.map(String.init)?.lowercased() ?? ""
        guard token.count == 64, token.allSatisfy(\.isHexDigit) else { return nil }
        return token
    }
}

/// State of the «SHA-256» field against the image's computed hash.
enum ChecksumStatus: Equatable {
    case empty, invalid, notComputed, match, mismatch

    init(expected text: String, computed: String?) {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self = .empty
        } else if let expected = Hashing.normalizeSHA256(text) {
            if let computed {
                self = computed.lowercased() == expected ? .match : .mismatch
            } else {
                self = .notComputed
            }
        } else {
            self = .invalid
        }
    }
}
