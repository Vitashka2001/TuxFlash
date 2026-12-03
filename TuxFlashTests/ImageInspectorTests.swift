import Foundation
import XCTest
@testable import TuxFlash

final class ImageInspectorTests: XCTestCase {
    private let sector = 2048

    // MARK: Synthetic images

    private func blank(sectors: Int = 40) -> Data {
        Data(count: sectors * sector)
    }

    private func addMBR(_ data: inout Data) {
        data[510] = 0x55
        data[511] = 0xAA
    }

    private func addGPT(_ data: inout Data) {
        data.replaceSubrange(512..<520, with: Array("EFI PART".utf8))
    }

    /// One ISO 9660 directory record.
    private func record(name: String, extent: UInt32, length: UInt32, directory: Bool) -> [UInt8] {
        let nameBytes: [UInt8] = name == "." ? [0] : name == ".." ? [1] : Array(name.utf8)
        var r = [UInt8](repeating: 0, count: 33 + nameBytes.count + (nameBytes.count % 2 == 0 ? 1 : 0))
        r[0] = UInt8(r.count)
        for i in 0..<4 {
            r[2 + i] = UInt8(truncatingIfNeeded: extent >> (8 * i))
            r[6 + 3 - i] = UInt8(truncatingIfNeeded: extent >> (8 * i))
            r[10 + i] = UInt8(truncatingIfNeeded: length >> (8 * i))
            r[14 + 3 - i] = UInt8(truncatingIfNeeded: length >> (8 * i))
        }
        r[25] = directory ? 0x02 : 0
        r[32] = UInt8(nameBytes.count)
        r.replaceSubrange(33..<(33 + nameBytes.count), with: nameBytes)
        return r
    }

    private func write(_ bytes: [UInt8], into data: inout Data, sectorIndex: Int, offset: Int = 0) {
        let start = sectorIndex * sector + offset
        data.replaceSubrange(start..<(start + bytes.count), with: bytes)
    }

    /// ISO 9660 with a PVD at sector 16, root directory at sector 20,
    /// and optionally `/SOURCES/<file>` (sector 23).
    private func iso(label: String, sourcesFile: String? = nil, padRootWithZeroRecord: Bool = false, labelPad: UInt8 = 0x20) -> Data {
        var data = blank()
        var pvd = [UInt8](repeating: 0, count: sector)
        pvd[0] = 1
        pvd.replaceSubrange(1..<6, with: Array("CD001".utf8))
        pvd[6] = 1
        let paddedLabel = Array(label.utf8) + [UInt8](repeating: labelPad, count: 32 - label.utf8.count)
        pvd.replaceSubrange(40..<72, with: paddedLabel)
        pvd[128] = UInt8(sector & 0xFF)
        pvd[129] = UInt8(sector >> 8)
        let rootRecord = record(name: ".", extent: 20, length: UInt32(sector * (padRootWithZeroRecord ? 2 : 1)), directory: true)
        pvd.replaceSubrange(156..<(156 + rootRecord.count), with: rootRecord)
        write(pvd, into: &data, sectorIndex: 16)

        var root = record(name: ".", extent: 20, length: UInt32(sector), directory: true)
            + record(name: "..", extent: 20, length: UInt32(sector), directory: true)
            + record(name: "BOOT", extent: 25, length: UInt32(sector), directory: true)
        if sourcesFile != nil {
            let sources = record(name: "SOURCES", extent: 23, length: UInt32(sector), directory: true)
            if padRootWithZeroRecord {
                // Put SOURCES in the root directory's second sector (21).
                write(sources, into: &data, sectorIndex: 21)
            } else {
                root += sources
            }
        }
        write(root, into: &data, sectorIndex: 20)

        if let sourcesFile {
            let files = record(name: ".", extent: 23, length: UInt32(sector), directory: true)
                + record(name: "..", extent: 20, length: UInt32(sector), directory: true)
                + record(name: "BOOT.WIM;1", extent: 30, length: 10, directory: false)
                + record(name: sourcesFile, extent: 31, length: 10, directory: false)
            write(files, into: &data, sectorIndex: 23)
        }
        return data
    }

    private func inspect(_ data: Data) throws -> ImageReport {
        try ImageInspector.inspect(DataImageReader(data: data))
    }

    // MARK: Tests

    func testHybridISOWithMBRAndGPT() throws {
        var data = iso(label: "Ubuntu 24.04 LTS amd64")
        addMBR(&data)
        addGPT(&data)
        let report = try inspect(data)
        XCTAssertEqual(report.kind, .hybridISO)
        XCTAssertTrue(report.hasMBR)
        XCTAssertTrue(report.hasGPT)
        XCTAssertEqual(report.volumeLabel, "Ubuntu 24.04 LTS amd64")
        XCTAssertEqual(report.typeDescription, "hybrid ISO (MBR + GPT)")
        XCTAssertNil(report.warning)
        XCTAssertNil(report.blockingReason)
    }

    func testHybridISOWithMBROnly() throws {
        var data = iso(label: "ARCH_202412")
        addMBR(&data)
        let report = try inspect(data)
        XCTAssertEqual(report.kind, .hybridISO)
        XCTAssertFalse(report.hasGPT)
        XCTAssertEqual(report.typeDescription, "hybrid ISO (MBR)")
    }

    func testLabelPaddedWithNULs() throws {
        XCTAssertEqual(try inspect(iso(label: "TUX_TEST", labelPad: 0)).volumeLabel, "TUX_TEST")
    }

    func testPlainISOWarns() throws {
        let report = try inspect(iso(label: "OLD_CD"))
        XCTAssertEqual(report.kind, .plainISO)
        XCTAssertEqual(report.warning, "Образ не схожий на hybrid ISO і може не завантажитись з USB")
        XCTAssertNil(report.blockingReason)
    }

    func testRawImageWithGPT() throws {
        var data = blank()
        addMBR(&data) // protective MBR
        addGPT(&data)
        let report = try inspect(data)
        XCTAssertEqual(report.kind, .rawImage)
        XCTAssertNil(report.volumeLabel)
        XCTAssertNil(report.warning)
    }

    func testUnknownImageWarns() throws {
        let report = try inspect(blank())
        XCTAssertEqual(report.kind, .unknown)
        XCTAssertNotNil(report.warning)
    }

    func testTinyFileDoesNotCrash() throws {
        XCTAssertEqual(try inspect(Data([1, 2, 3])).kind, .unknown)
        XCTAssertEqual(try inspect(Data()).kind, .unknown)
    }

    func testWindowsByVolumeLabel() throws {
        for label in ["CCCOMA_X64FRE_EN-US_DV9", "CPBA_X64FRE_UK-UA_DV5"] {
            var data = iso(label: label)
            addMBR(&data)
            let report = try inspect(data)
            XCTAssertTrue(report.isWindows, label)
            XCTAssertNotNil(report.blockingReason)
            XCTAssertNil(report.warning)
        }
    }

    func testWindowsBySourcesInstallWim() throws {
        XCTAssertTrue(try inspect(iso(label: "MY_WIN", sourcesFile: "INSTALL.WIM;1")).isWindows)
        XCTAssertTrue(try inspect(iso(label: "MY_WIN", sourcesFile: "INSTALL.ESD;1")).isWindows)
    }

    func testDirectoryWalkSkipsSectorPadding() throws {
        XCTAssertTrue(try inspect(iso(label: "MY_WIN", sourcesFile: "INSTALL.WIM;1", padRootWithZeroRecord: true)).isWindows)
    }

    func testLinuxISOWithSourcesButNoInstallWim() throws {
        XCTAssertFalse(try inspect(iso(label: "DEBIAN", sourcesFile: "README.TXT;1")).isWindows)
    }

    func testFileReaderMatchesDataReader() throws {
        var data = iso(label: "FEDORA-WS-LIVE")
        addMBR(&data)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tuxflash-\(UUID().uuidString).iso")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try ImageInspector.inspect(url: url), try inspect(data))
    }

    func testSHA256Normalization() {
        let hash = String(repeating: "aB", count: 32)
        XCTAssertEqual(Hashing.normalizeSHA256("  \(hash)  ubuntu.iso\n"), hash.lowercased())
        XCTAssertNil(Hashing.normalizeSHA256("abc"))
        XCTAssertNil(Hashing.normalizeSHA256(String(repeating: "z", count: 64)))
    }
}
