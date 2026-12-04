import Foundation
import XCTest
@testable import TuxFlash

final class DiskUsageTests: XCTestCase {
    private let gb: Int64 = 1_000_000_000

    private func partition(
        _ bsdName: String, _ size: Int64, name: String? = nil, kind: String? = nil, type: String? = nil,
        content: String? = nil, mounted: String? = nil
    ) -> PartitionInfo {
        PartitionInfo(bsdName: bsdName, sizeBytes: size, volumeName: name, volumeKind: kind, volumeType: type,
                      content: content, mountPath: mounted.map { URL(fileURLWithPath: $0) })
    }

    func testMountedVolumeUsesFinderNumbers() {
        let usage = DiskUsage.make(
            diskSize: 64 * gb,
            partitions: [partition("disk4s1", 64 * gb - 1_048_576, name: "USB", kind: "msdos", type: "MS-DOS (FAT32)", mounted: "/Volumes/USB")],
            space: { _ in VolumeSpace(total: 63 * gb, available: 50 * gb) }
        )
        XCTAssertEqual(usage.used, 13 * gb)
        XCTAssertEqual(usage.free, 50 * gb)
        XCTAssertEqual(usage.unmounted, 0)
        XCTAssertTrue(usage.hasMountedVolume)
        XCTAssertTrue(usage.isNegligible(usage.unallocated)) // the 1 MiB alignment gap
        XCTAssertEqual(usage.mainSegment?.shortTitle, "USB · FAT32")
    }

    func testHybridISOIsUnmountedAndClampedToTheDisk() {
        // A hybrid ISO: the EFI partition lies inside the ISO partition.
        let usage = DiskUsage.make(
            diskSize: 32 * gb,
            partitions: [
                partition("disk4s2", 5_000_000, content: "EFI"),
                partition("disk4s1", 6 * gb, name: "Ubuntu", kind: "cd9660"),
            ],
            space: { _ in XCTFail("nothing is mounted"); return nil }
        )
        XCTAssertEqual(usage.segments.map(\.id), ["disk4s1", "disk4s2"]) // disk order
        XCTAssertEqual(usage.unmounted, 6 * gb + 5_000_000)
        XCTAssertEqual(usage.unallocated, 32 * gb - 6 * gb - 5_000_000)
        XCTAssertFalse(usage.hasMountedVolume)
        XCTAssertEqual(usage.mainSegment?.shortTitle, "Ubuntu · ISO 9660")
    }

    func testPartitionsNeverExceedTheDisk() {
        let usage = DiskUsage.make(
            diskSize: 4 * gb,
            partitions: [partition("disk4s1", 3 * gb, kind: "cd9660"), partition("disk4s2", 3 * gb, content: "Linux")],
            space: { _ in nil }
        )
        XCTAssertEqual(usage.segments.map(\.size), [3 * gb, 1 * gb])
        XCTAssertEqual(usage.unallocated, 0)
    }

    func testEmptyDiskIsAllUnallocated() {
        let usage = DiskUsage.make(diskSize: 8 * gb, partitions: [], space: { _ in nil })
        XCTAssertTrue(usage.segments.isEmpty)
        XCTAssertEqual(usage.unallocated, 8 * gb)
        XCTAssertNil(usage.mainSegment)
    }

    func testVolumeThatVanishedCountsAsUnmounted() {
        let usage = DiskUsage.make(
            diskSize: 8 * gb,
            partitions: [partition("disk4s1", 8 * gb, kind: "exfat", mounted: "/Volumes/GONE")],
            space: { _ in nil }
        )
        XCTAssertEqual(usage.unmounted, 8 * gb)
    }

    func testPartitionNumbers() {
        XCTAssertEqual(partition("disk4s1", 1).number, 1)
        XCTAssertEqual(partition("disk12s10", 1).number, 10)
        XCTAssertEqual(partition("disk4", 1).number, 0)
    }

    func testFormatNames() {
        XCTAssertEqual(partition("disk4s1", 1, kind: "msdos", type: "MS-DOS (FAT32)").formatName, "FAT32")
        XCTAssertEqual(partition("disk4s1", 1, kind: "exfat").formatName, "exFAT")
        XCTAssertEqual(partition("disk4s1", 1, content: "0FC63DAF-8483-4772-8E79-3D69D8477DE4").formatName, "Linux")
        XCTAssertEqual(partition("disk4s1", 1, content: "Linux").formatName, "Linux")
        XCTAssertEqual(partition("disk4s1", 1, content: "C12A7328-F81F-11D2-BA4B-00A0C93EC93B").formatName, "EFI")
        // A written Ubuntu image: "Microsoft Basic Data" type, no readable file system, GPT name "ISO9660".
        var iso = partition("disk4s1", 1, content: "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7")
        iso.mediaName = "ISO9660"
        XCTAssertEqual(iso.formatName, "ISO 9660")
        XCTAssertNotEqual(partition("disk4s1", 1, content: "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7").formatName, "Windows")
    }
}
