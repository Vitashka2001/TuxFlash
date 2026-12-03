import Foundation
import XCTest
@testable import TuxFlash

/// п.8: low-level failures become the right human message.
final class ErrorHandlingTests: XCTestCase {
    func testPulledStickDuringWrite() {
        XCTAssertEqual(AppState.humanize(.io(.write, offset: 4096, errno: EIO), diskStillPresent: false), .diskRemoved)
        XCTAssertEqual(AppState.humanize(.io(.write, offset: 4096, errno: ENXIO), diskStillPresent: true), .diskRemoved)
        XCTAssertEqual(AppState.humanize(.io(.read, offset: 0, errno: ENODEV), diskStillPresent: true), .diskRemoved)
        XCTAssertEqual(AppState.humanize(.verificationFailed, diskStillPresent: false), .diskRemoved)
    }

    func testIOErrorKeepsOffsetWhenStickIsStillThere() {
        let error = OperationError.io(.write, offset: 1_048_576, errno: EIO)
        XCTAssertEqual(AppState.humanize(error, diskStillPresent: true), error)
        XCTAssertTrue(error.userMessage.contains("1048576"))
        XCTAssertTrue(error.userMessage.hasPrefix("Помилка запису"))
    }

    func testWriteProtection() {
        XCTAssertEqual(AppState.humanize(.io(.write, offset: 0, errno: EROFS), diskStillPresent: true), .writeProtected)
        XCTAssertEqual(AuthorizedDeviceOpener.classifyFailure(status: 1, stderr: "open: Read-only file system"), .writeProtected)
    }

    func testBusyDevice() {
        XCTAssertEqual(
            AuthorizedDeviceOpener.classifyFailure(status: 1, stderr: "open: Resource busy"),
            .unmountFailed("open: Resource busy")
        )
    }

    func testVerificationMessageMentionsFakeCapacity() {
        XCTAssertTrue(OperationError.verificationFailed.userMessage.contains("фейковий об'єм"))
        XCTAssertEqual(AppState.humanize(.verificationFailed, diskStillPresent: true), .verificationFailed)
    }

    func testAuthorizationCancelIsSilent() {
        XCTAssertTrue(OperationError.authorizationCancelled.isSilent)
        XCTAssertFalse(OperationError.cancelled.isSilent)
    }

    func testDroppedFileTypes() {
        XCTAssertTrue(AppState.isSupportedImage(URL(fileURLWithPath: "/tmp/ubuntu-24.04.iso")))
        XCTAssertTrue(AppState.isSupportedImage(URL(fileURLWithPath: "/tmp/raspios.IMG")))
        XCTAssertFalse(AppState.isSupportedImage(URL(fileURLWithPath: "/tmp/raspios.img.xz")))
        XCTAssertFalse(AppState.isSupportedImage(URL(fileURLWithPath: "/tmp/notes.txt")))
    }
}
