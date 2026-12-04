import DiskArbitration
import Foundation
import XCTest
@testable import TuxFlash

/// `DiskFilter` against mock `DADiskCopyDescription` dictionaries.
final class DiskFilterTests: XCTestCase {
    private static let gib: Int64 = 1024 * 1024 * 1024

    /// A typical USB stick, as DiskArbitration describes it.
    private func usbStick(
        bsd: String = "disk4",
        size: Int64 = 31_004_295_168,
        overrides: [CFString: Any?] = [:]
    ) -> [String: Any] {
        var d: [String: Any] = [
            kDADiskDescriptionMediaBSDNameKey as String: bsd,
            kDADiskDescriptionMediaWholeKey as String: true,
            kDADiskDescriptionDeviceInternalKey as String: false,
            kDADiskDescriptionMediaRemovableKey as String: true,
            kDADiskDescriptionMediaEjectableKey as String: true,
            kDADiskDescriptionMediaWritableKey as String: true,
            kDADiskDescriptionMediaSizeKey as String: NSNumber(value: size),
            kDADiskDescriptionMediaContentKey as String: "FDisk_partition_scheme",
            kDADiskDescriptionMediaNameKey as String: "SanDisk Ultra Media",
            kDADiskDescriptionDeviceVendorKey as String: "SanDisk ",
            kDADiskDescriptionDeviceModelKey as String: "Ultra           ",
            kDADiskDescriptionDeviceProtocolKey as String: "USB",
            kDADiskDescriptionDevicePathKey as String: "IODeviceTree:/arm-io/usb-drd1/IOMassStorage",
        ]
        for (key, value) in overrides {
            d[key as String] = value
        }
        return d
    }

    private func evaluate(_ d: [String: Any], protected: Set<String> = ["disk0", "disk3"]) -> Result<DiskInfo, DiskRejection> {
        DiskFilter.evaluate(d, protectedDisks: protected)
    }

    func testAcceptsExternalUSBStick() throws {
        let info = try evaluate(usbStick()).get()
        XCTAssertEqual(info.bsdName, "disk4")
        XCTAssertEqual(info.productName, "SanDisk Ultra")
        XCTAssertTrue(info.isWritable)
        XCTAssertEqual(info.displayName, "SanDisk Ultra (disk4) — 28,9 ГБ")
    }

    func testRejectsInternalSSD() {
        let d = usbStick(bsd: "disk0", overrides: [
            kDADiskDescriptionDeviceInternalKey: true,
            kDADiskDescriptionMediaRemovableKey: false,
            kDADiskDescriptionMediaEjectableKey: false,
            kDADiskDescriptionDeviceProtocolKey: "Apple Fabric",
        ])
        XCTAssertEqual(evaluate(d, protected: []), .failure(.internalDisk))
    }

    func testRejectsDiskWithUnknownLocation() {
        let d = usbStick(overrides: [kDADiskDescriptionDeviceInternalKey: nil])
        XCTAssertEqual(evaluate(d), .failure(.internalDisk))
    }

    func testAcceptsBuiltInSDCardReader() throws {
        let d = usbStick(bsd: "disk5", overrides: [
            kDADiskDescriptionDeviceInternalKey: true,
            kDADiskDescriptionDeviceProtocolKey: "Secure Digital",
        ])
        XCTAssertEqual(try evaluate(d).get().bsdName, "disk5")
    }

    func testRejectsDiskImageByModel() {
        let d = usbStick(bsd: "disk6", overrides: [
            kDADiskDescriptionDeviceModelKey: "Disk Image",
            kDADiskDescriptionDeviceProtocolKey: "Disk Image",
        ])
        XCTAssertEqual(evaluate(d), .failure(.virtualDisk))
    }

    func testRejectsVirtualInterface() {
        let d = usbStick(bsd: "disk6", overrides: [kDADiskDescriptionDeviceProtocolKey: "Virtual Interface"])
        XCTAssertEqual(evaluate(d), .failure(.virtualDisk))
    }

    func testRejectsSynthesizedAPFSContainer() {
        let byContent = usbStick(bsd: "disk7", overrides: [
            kDADiskDescriptionMediaContentKey: DiskFilter.apfsContainerContent,
        ])
        let byName = usbStick(bsd: "disk7", overrides: [kDADiskDescriptionMediaNameKey: "AppleAPFSMedia"])
        XCTAssertEqual(evaluate(byContent), .failure(.apfsContainer))
        XCTAssertEqual(evaluate(byName), .failure(.apfsContainer))
    }

    func testRejectsSystemDiskEvenWhenExternal() {
        // macOS booted from an external USB SSD: disk3 backs "/".
        let d = usbStick(bsd: "disk3")
        XCTAssertEqual(evaluate(d, protected: ["disk3", "disk4"]), .failure(.systemDisk))
    }

    func testRejectsPartitions() {
        let d = usbStick(bsd: "disk4s1", overrides: [kDADiskDescriptionMediaWholeKey: false])
        XCTAssertEqual(evaluate(d), .failure(.notWholeDisk))
    }

    func testRejectsEmptyCardReader() {
        let d = usbStick(overrides: [kDADiskDescriptionMediaSizeKey: NSNumber(value: 0)])
        XCTAssertEqual(evaluate(d), .failure(.noMedia))
    }

    func testKeepsWriteProtectedDiskButMarksIt() throws {
        let info = try evaluate(usbStick(overrides: [kDADiskDescriptionMediaWritableKey: false])).get()
        XCTAssertFalse(info.isWritable)
        XCTAssertTrue(info.displayName.hasSuffix("[лише читання]"))
    }

    func testHidesLargeDisksUnlessAsked() throws {
        let stick = try evaluate(usbStick(bsd: "disk4", size: 238 * Self.gib)).get() // "256 GB" stick
        let hdd = try evaluate(usbStick(bsd: "disk5", size: 931 * Self.gib)).get()   // 1 TB HDD
        XCTAssertEqual(DiskFilter.visible([hdd, stick], showLargeDisks: false), [stick])
        XCTAssertEqual(DiskFilter.visible([hdd, stick], showLargeDisks: true), [stick, hdd])
    }

    func testSortsByUnitNumber() throws {
        let a = try evaluate(usbStick(bsd: "disk10")).get()
        let b = try evaluate(usbStick(bsd: "disk4")).get()
        XCTAssertEqual(DiskFilter.visible([a, b], showLargeDisks: false).map(\.bsdName), ["disk4", "disk10"])
    }

    func testProductNameAvoidsDuplicateVendor() throws {
        let info = try evaluate(usbStick(overrides: [
            kDADiskDescriptionDeviceVendorKey: "Kingston",
            kDADiskDescriptionDeviceModelKey: "Kingston DataTraveler 3.0",
        ])).get()
        XCTAssertEqual(info.productName, "Kingston DataTraveler 3.0")
    }

    /// Real case: a SanDisk 3.2Gen1 stick reports vendor "USB" and the brand inside the model.
    func testPlaceholderVendorIsDropped() throws {
        let info = try evaluate(usbStick(bsd: "disk5", size: 61_524_148_224, overrides: [
            kDADiskDescriptionDeviceVendorKey: "USB",
            kDADiskDescriptionDeviceModelKey: "SanDisk 3.2Gen1",
        ])).get()
        XCTAssertEqual(info.productName, "SanDisk 3.2Gen1")
        XCTAssertEqual(info.displayName, "SanDisk 3.2Gen1 (disk5) — 57,3 ГБ")
    }

    func testSameDeviceNeedsTheSameMedium() {
        var a = DiskInfo(bsdName: "disk4", vendor: "SanDisk", model: "Ultra", sizeBytes: 32_000_000_000,
                         isWritable: true, isRemovable: true, busProtocol: "USB")
        var b = a
        XCTAssertTrue(a.isSameDevice(as: b), "medium unknown on both sides: name, model and size decide")
        a.mediaID = 100
        b.mediaID = 100
        XCTAssertTrue(a.isSameDevice(as: b))
        b.mediaID = 200 // an identical stick that took the same BSD name
        XCTAssertFalse(a.isSameDevice(as: b))
    }

    func testWholeDiskNameParsing() {
        XCTAssertEqual(SystemDisk.wholeDiskName(of: "disk3s1s1"), "disk3")
        XCTAssertEqual(SystemDisk.wholeDiskName(of: "disk12"), "disk12")
        XCTAssertNil(SystemDisk.wholeDiskName(of: "rdisk4"))
    }

    func testProtectedDisksIncludeRootOnThisMac() {
        let root = SystemDisk.mountedDeviceBSDName(for: "/").flatMap(SystemDisk.wholeDiskName(of:))
        XCTAssertTrue(root != nil)
        XCTAssertTrue(SystemDisk.protectedWholeDisks().contains(root ?? "—"))
    }
}
