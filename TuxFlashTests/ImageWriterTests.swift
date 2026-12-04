import CryptoKit
import Foundation
import XCTest
@testable import TuxFlash

final class ImageWriterTests: XCTestCase {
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
        Data((0..<count).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
    }

    private func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Writes `image` onto a "device" file pre-filled with 0xEE and returns the device bytes.
    private func writeImage(_ image: Data, deviceSize: Int, progress: inout [Int64]) throws -> (Data, String) {
        let imageURL = try tempFile(image)
        let deviceURL = try tempFile(Data(repeating: 0xEE, count: deviceSize))
        let fd = open(deviceURL.path, O_RDWR)
        XCTAssertGreaterThanOrEqual(fd, 0)
        defer { close(fd) }
        var reported: [Int64] = []
        let hash = try ImageWriter.write(
            image: imageURL, imageSize: Int64(image.count), deviceFD: fd, cancel: CancelToken()
        ) { reported.append($0) }
        progress = reported
        return (try Data(contentsOf: deviceURL), hash)
    }

    func testWritesImageBytesAndHashesOnTheFly() throws {
        let image = pattern(9 * 1024 * 1024 + 4096) // 3 blocks, last one partial
        var progress: [Int64] = []
        let (device, hash) = try writeImage(image, deviceSize: 16 * 1024 * 1024, progress: &progress)
        XCTAssertEqual(device.prefix(image.count), image)
        XCTAssertEqual(hash, sha256(image))
        XCTAssertEqual(progress, [4 * 1024 * 1024, 8 * 1024 * 1024, Int64(image.count)])
        XCTAssertTrue(device[image.count...].allSatisfy { $0 == 0xEE }, "nothing past the image is touched")
    }

    func testPaddingFollowsTheDeviceBlockSize() throws {
        // A "4Kn" device: the last partial block is padded to 4096, not 512.
        let image = pattern(5000)
        let imageURL = try tempFile(image)
        let deviceURL = try tempFile(Data(repeating: 0xEE, count: 16384))
        let fd = open(deviceURL.path, O_RDWR)
        defer { close(fd) }
        _ = try ImageWriter.write(image: imageURL, imageSize: 5000, deviceFD: fd, sectorSize: 4096, cancel: CancelToken()) { _ in }
        let device = try Data(contentsOf: deviceURL)
        XCTAssertEqual(device.prefix(5000), image)
        XCTAssertTrue(device[5000..<8192].allSatisfy { $0 == 0 }, "padded up to the next 4096-byte block")
        XCTAssertTrue(device[8192...].allSatisfy { $0 == 0xEE })
    }

    func testImageThatChangedSizeIsRefusedBeforeWriting() throws {
        let imageURL = try tempFile(pattern(4096))
        XCTAssertThrowsError(try ImageWriter.openImage(imageURL, expectedSize: 8192)) {
            guard case .imageRead? = $0 as? OperationError else { return XCTFail("\($0)") }
        }
        let fd = try ImageWriter.openImage(imageURL, expectedSize: 4096)
        XCTAssertGreaterThanOrEqual(fd, 0)
        close(fd)
    }

    func testOddSizedImageIsZeroPaddedToSector() throws {
        let image = pattern(1000)
        var progress: [Int64] = []
        let (device, hash) = try writeImage(image, deviceSize: 4096, progress: &progress)
        XCTAssertEqual(device.prefix(1000), image)
        XCTAssertTrue(device[1000..<1024].allSatisfy { $0 == 0 }, "padding to 512 is zeros")
        XCTAssertTrue(device[1024...].allSatisfy { $0 == 0xEE })
        XCTAssertEqual(hash, sha256(image), "hash covers the image, not the padding")
        XCTAssertEqual(progress, [1000])
    }

    func testCancelStopsBeforeWriting() throws {
        let imageURL = try tempFile(pattern(4096))
        let deviceURL = try tempFile(Data(repeating: 0xEE, count: 4096))
        let fd = open(deviceURL.path, O_RDWR)
        defer { close(fd) }
        let token = CancelToken()
        token.cancel()
        XCTAssertThrowsError(try ImageWriter.write(image: imageURL, imageSize: 4096, deviceFD: fd, cancel: token) { _ in }) {
            XCTAssertEqual($0 as? OperationError, .cancelled)
        }
        XCTAssertTrue(try Data(contentsOf: deviceURL).allSatisfy { $0 == 0xEE })
    }

    func testImageShorterThanExpectedFails() throws {
        let imageURL = try tempFile(pattern(1000))
        let deviceURL = try tempFile(Data(count: 8192))
        let fd = open(deviceURL.path, O_RDWR)
        defer { close(fd) }
        XCTAssertThrowsError(try ImageWriter.write(image: imageURL, imageSize: 5000, deviceFD: fd, cancel: CancelToken()) { _ in }) {
            guard case .imageRead? = $0 as? OperationError else { return XCTFail("unexpected \($0)") }
        }
    }

    func testMissingImageFails() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("tuxflash-missing-\(UUID().uuidString)")
        XCTAssertThrowsError(try ImageWriter.write(image: missing, imageSize: 512, deviceFD: -1, cancel: CancelToken()) { _ in }) {
            guard case .imageRead? = $0 as? OperationError else { return XCTFail("unexpected \($0)") }
        }
    }
}
