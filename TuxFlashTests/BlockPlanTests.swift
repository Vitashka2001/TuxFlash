import Foundation
import XCTest
@testable import TuxFlash

final class BlockPlanTests: XCTestCase {
    private let mib = 1024 * 1024

    func testBlocksCoverRangeExactly() {
        let total = Int64(10 * mib + 300)
        let blocks = Array(BlockPlan(totalBytes: total, blockSize: 4 * mib))
        XCTAssertEqual(blocks.count, 3)
        XCTAssertEqual(blocks.first?.lowerBound, 0)
        XCTAssertEqual(blocks.last?.upperBound, total)
        XCTAssertEqual(blocks.last?.count, 2 * mib + 300)
        for (a, b) in zip(blocks, blocks.dropFirst()) {
            XCTAssertEqual(a.upperBound, b.lowerBound)
        }
        XCTAssertEqual(BlockPlan(totalBytes: total, blockSize: 4 * mib).blockCount, 3)
    }

    func testExactMultipleHasNoTinyTail() {
        let blocks = Array(BlockPlan(totalBytes: Int64(8 * mib), blockSize: 4 * mib))
        XCTAssertEqual(blocks.map(\.count), [4 * mib, 4 * mib])
    }

    func testOffsetRangeAndEmpty() {
        let blocks = Array(BlockPlan(range: 100..<250, blockSize: 100))
        XCTAssertEqual(blocks, [100..<200, 200..<250])
        XCTAssertTrue(Array(BlockPlan(totalBytes: 0, blockSize: 512)).isEmpty)
        XCTAssertEqual(BlockPlan(totalBytes: 0, blockSize: 512).blockCount, 0)
    }

    func testSectorPadding() {
        XCTAssertEqual(Sector.paddedLength(0), 0)
        XCTAssertEqual(Sector.paddedLength(1), 512)
        XCTAssertEqual(Sector.paddedLength(512), 512)
        XCTAssertEqual(Sector.paddedLength(513), 1024)
        XCTAssertEqual(Sector.paddedLength(4 * mib - 7), 4 * mib)
    }

    func testEdgeRanges() {
        let edge = Int64(mib)
        XCTAssertEqual(DiskWiper.edgeRanges(diskSize: 0), [])
        XCTAssertEqual(DiskWiper.edgeRanges(diskSize: 16 * edge), [0..<edge, 15 * edge..<16 * edge])
        XCTAssertEqual(DiskWiper.edgeRanges(diskSize: edge + 512), [0..<(edge + 512)])
    }

    /// Zero-fills the edges of a temp "disk" full of 0xFF and checks every byte.
    func testWiperZeroesOnlyRequestedRanges() throws {
        let size = 6 * mib
        let (url, fd) = try makeFile(size: size, fill: 0xFF)
        defer { close(fd); try? FileManager.default.removeItem(at: url) }

        let ranges = DiskWiper.edgeRanges(diskSize: Int64(size))
        var reported: [Int64] = []
        try DiskWiper.zero(fd: fd, ranges: ranges, cancel: CancelToken()) { reported.append($0) }

        let data = try Data(contentsOf: url)
        XCTAssertEqual(data.count, size)
        XCTAssertTrue(data.prefix(mib).allSatisfy { $0 == 0 })
        XCTAssertTrue(data.suffix(mib).allSatisfy { $0 == 0 })
        XCTAssertTrue(data[mib..<(size - mib)].allSatisfy { $0 == 0xFF })
        XCTAssertEqual(reported.last, Int64(2 * mib))
    }

    func testWiperStopsWhenCancelled() throws {
        let (url, fd) = try makeFile(size: mib, fill: 0xFF)
        defer { close(fd); try? FileManager.default.removeItem(at: url) }
        let token = CancelToken()
        token.cancel()
        XCTAssertThrowsError(try DiskWiper.zero(fd: fd, ranges: [0..<Int64(mib)], cancel: token) { _ in }) { error in
            XCTAssertEqual(error as? OperationError, .cancelled)
        }
    }

    func testWriteErrorReportsOffset() {
        var buffer = [UInt8](repeating: 0, count: 512)
        XCTAssertThrowsError(try DiskWiper.writeFully(fd: -1, buffer: &buffer, length: 512, offset: 4096)) { error in
            XCTAssertEqual(error as? OperationError, .io(.write, offset: 4096, errno: EBADF))
        }
    }

    private func makeFile(size: Int, fill: UInt8) throws -> (URL, Int32) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tuxflash-\(UUID().uuidString).bin")
        try Data(repeating: fill, count: size).write(to: url)
        let fd = open(url.path, O_RDWR)
        XCTAssertGreaterThanOrEqual(fd, 0)
        return (url, fd)
    }
}
