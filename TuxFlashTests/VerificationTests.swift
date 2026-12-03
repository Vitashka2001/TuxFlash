import CryptoKit
import Foundation
import XCTest
@testable import TuxFlash

final class VerificationTests: XCTestCase {
    private var cleanup: [URL] = []

    override func tearDown() {
        cleanup.forEach { try? FileManager.default.removeItem(at: $0) }
        cleanup.removeAll()
        super.tearDown()
    }

    private func tempFile(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tuxflash-\(UUID().uuidString)")
        try data.write(to: url)
        cleanup.append(url)
        return url
    }

    private func pattern(_ count: Int) -> Data {
        Data((0..<count).map { UInt8(truncatingIfNeeded: $0 &* 13 &+ 1) })
    }

    private func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Runs `verify` against a "device" file with the given contents.
    private func verify(device: Data, length: Int, expected: String) throws {
        let url = try tempFile(device)
        let fd = open(url.path, O_RDONLY)
        XCTAssertGreaterThanOrEqual(fd, 0)
        defer { close(fd) }
        try ImageWriter.verify(deviceFD: fd, length: Int64(length), expectedSHA256: expected, cancel: CancelToken()) { _ in }
    }

    func testVerifyPassesForIdenticalBytesWithPadding() throws {
        let image = pattern(5 * 1024 * 1024 + 100) // odd size: last read is sector-padded
        var device = image + Data(count: 412)        // zero padding up to the sector
        device += Data(repeating: 0xEE, count: 1024 * 1024)
        XCTAssertNoThrow(try verify(device: device, length: image.count, expected: hex(image)))
    }

    func testVerifyFailsOnSingleFlippedByte() throws {
        let image = pattern(3 * 1024 * 1024)
        var device = image
        device[2_000_000] ^= 0x01
        XCTAssertThrowsError(try verify(device: device, length: image.count, expected: hex(image))) {
            XCTAssertEqual($0 as? OperationError, .verificationFailed)
        }
    }

    /// A fake-capacity stick ends (or wraps) before the image does.
    func testVerifyFailsWhenDeviceIsShorterThanImage() throws {
        let image = pattern(2 * 1024 * 1024)
        XCTAssertThrowsError(try verify(device: image.prefix(1024 * 1024), length: image.count, expected: hex(image))) {
            XCTAssertEqual($0 as? OperationError, .verificationFailed)
        }
    }

    func testVerifyAcceptsUppercaseExpectedHash() throws {
        let image = pattern(4096)
        XCTAssertNoThrow(try verify(device: image, length: image.count, expected: hex(image).uppercased()))
    }

    func testVerifyReportsReadErrorWithOffset() {
        XCTAssertThrowsError(try ImageWriter.verify(deviceFD: -1, length: 512, expectedSHA256: "", cancel: CancelToken()) { _ in }) {
            XCTAssertEqual($0 as? OperationError, .io(.read, offset: 0, errno: EBADF))
        }
    }

    func testFileSHA256MatchesCryptoKitAndReportsProgress() throws {
        let data = pattern(9 * 1024 * 1024 + 3)
        let url = try tempFile(data)
        var progress: [Int64] = []
        let hash = try Hashing.sha256(of: url, cancel: CancelToken()) { progress.append($0) }
        XCTAssertEqual(hash, hex(data))
        XCTAssertEqual(progress.last, Int64(data.count))
        XCTAssertEqual(progress, progress.sorted())
    }

    func testKnownVector() throws {
        let url = try tempFile(Data("abc".utf8))
        XCTAssertEqual(
            try Hashing.sha256(of: url, cancel: CancelToken()) { _ in },
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    func testFileSHA256Cancel() throws {
        let url = try tempFile(pattern(1024))
        let token = CancelToken()
        token.cancel()
        XCTAssertThrowsError(try Hashing.sha256(of: url, cancel: token) { _ in }) {
            XCTAssertEqual($0 as? OperationError, .cancelled)
        }
    }

    func testChecksumStatus() {
        let hash = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        XCTAssertEqual(ChecksumStatus(expected: "", computed: hash), .empty)
        XCTAssertEqual(ChecksumStatus(expected: "   ", computed: nil), .empty)
        XCTAssertEqual(ChecksumStatus(expected: "abc", computed: hash), .invalid)
        XCTAssertEqual(ChecksumStatus(expected: hash, computed: nil), .notComputed)
        XCTAssertEqual(ChecksumStatus(expected: hash.uppercased() + "  ubuntu.iso", computed: hash), .match)
        XCTAssertEqual(ChecksumStatus(expected: String(hash.reversed()), computed: hash), .mismatch)
    }
}
