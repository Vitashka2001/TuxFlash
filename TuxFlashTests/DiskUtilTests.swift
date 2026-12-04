import Foundation
import XCTest
@testable import TuxFlash

final class DiskUtilTests: XCTestCase {
    /// Labels that would break naive quoting. Several are valid FAT32 labels.
    private let nastyLabels = [
        "USB", "O'NEIL", "A\"B", "$(REBOOT)", "`ID`", "A;RM -RF", "BACK\\SLASH",
        "'\"'\"'", "$HOME", "A&B|C", "Флешка", "  ", "",
    ]

    func testEraseDiskArguments() {
        XCTAssertEqual(
            DiskUtil.eraseDiskArguments(fileSystem: .fat32, label: "USB", scheme: .mbr, device: "/dev/disk4"),
            ["eraseDisk", "FAT32", "USB", "MBRFormat", "/dev/disk4"]
        )
        XCTAssertEqual(
            DiskUtil.eraseDiskArguments(fileSystem: .exfat, label: "Data", scheme: .gpt, device: "/dev/disk5"),
            ["eraseDisk", "ExFAT", "Data", "GPT", "/dev/disk5"]
        )
    }

    func testShellQuote() {
        XCTAssertEqual(DiskUtil.shellQuote("USB"), "'USB'")
        XCTAssertEqual(DiskUtil.shellQuote("O'NEIL"), "'O'\\''NEIL'")
        XCTAssertEqual(DiskUtil.shellQuote(""), "''")
    }

    func testAppleScriptLiteral() {
        XCTAssertEqual(DiskUtil.appleScriptLiteral("plain"), "\"plain\"")
        XCTAssertEqual(DiskUtil.appleScriptLiteral("a\"b"), "\"a\\\"b\"")
        XCTAssertEqual(DiskUtil.appleScriptLiteral("a\\b"), "\"a\\\\b\"")
    }

    func testAdminScriptShape() {
        let script = DiskUtil.adminScript("/usr/sbin/diskutil", ["eraseDisk", "FAT32", "O'NEIL", "MBRFormat", "/dev/disk4"])
        XCTAssertEqual(
            script,
            #"do shell script "'/usr/sbin/diskutil' 'eraseDisk' 'FAT32' 'O'\\''NEIL' 'MBRFormat' '/dev/disk4'" with administrator privileges"#
        )
    }

    /// The shell must receive every argument verbatim — no expansion, no injection.
    func testShellCommandRoundTripsThroughSh() throws {
        for label in nastyLabels {
            let output = try run("/bin/sh", ["-c", DiskUtil.shellCommand("/usr/bin/printf", ["%s", label])])
            XCTAssertEqual(output, label, "label: \(label)")
        }
    }

    /// Same, through the AppleScript layer used for the admin fallback
    /// (`do shell script` without privileges, so no password prompt).
    func testAppleScriptRoundTripsThroughOsascript() throws {
        for label in nastyLabels {
            let script = "do shell script " + DiskUtil.appleScriptLiteral(DiskUtil.shellCommand("/usr/bin/printf", ["%s", label]))
            let output = try run("/usr/bin/osascript", ["-e", script])
            XCTAssertEqual(output.trimmingCharacters(in: .newlines), label, "label: \(label)")
        }
    }

    func testPermissionErrorDetection() {
        XCTAssertTrue(DiskUtil.isPermissionError("Error: -69877: Couldn't open device"))
        XCTAssertTrue(DiskUtil.isPermissionError("newfs_msdos: /dev/rdisk4s1: Permission denied"))
        XCTAssertFalse(DiskUtil.isPermissionError("Error: -69888: Couldn't unmount disk"))
        XCTAssertFalse(DiskUtil.isPermissionError("Finished erase on disk4"))
    }

    func testUserCancelDetection() {
        XCTAssertTrue(DiskUtil.isUserCancelled("0:96: execution error: User canceled. (-128)"))
        XCTAssertFalse(DiskUtil.isUserCancelled("execution error: diskutil failed (1)"))
    }

    func testMountBlockerMatchesOnlyItsDisk() {
        XCTAssertTrue(MountBlocker.belongs("disk4", to: "disk4"))
        XCTAssertTrue(MountBlocker.belongs("disk4s1", to: "disk4"))
        XCTAssertTrue(MountBlocker.belongs("disk4s12", to: "disk4"))
        XCTAssertFalse(MountBlocker.belongs("disk40", to: "disk4"))
        XCTAssertFalse(MountBlocker.belongs("disk40s1", to: "disk4"))
        XCTAssertFalse(MountBlocker.belongs("disk3s1", to: "disk4"))
    }

    func testAuthopenFailureClassification() {
        XCTAssertEqual(AuthorizedDeviceOpener.classifyFailure(status: 1, stderr: ""), .authorizationCancelled)
        // A crash prints nothing either, but must not pass for a quiet cancel.
        guard case .authorizationFailed = AuthorizedDeviceOpener.classifyFailure(status: 9, stderr: "", crashed: true) else {
            return XCTFail("a crashed authopen is a failure")
        }
        XCTAssertEqual(AuthorizedDeviceOpener.classifyFailure(status: 1, stderr: "authorization canceled"), .authorizationCancelled)
        XCTAssertEqual(
            AuthorizedDeviceOpener.classifyFailure(status: 1, stderr: "open: Resource busy"),
            .unmountFailed("open: Resource busy")
        )
    }

    private func run(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        return String(decoding: data, as: UTF8.self)
    }
}
