import Foundation
import XCTest
@testable import TuxFlash

final class AuthorizedDeviceOpenerTests: XCTestCase {
    /// Full authopen → socketpair → SCM_RIGHTS round trip on a file the user
    /// already owns (no authorization prompt is shown for it).
    func testReceivesWorkingDescriptorFromAuthopen() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tuxflash-\(UUID().uuidString).bin")
        try Data("hello".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let device = try await AuthorizedDeviceOpener().open(path: url.path)
        var buffer = [UInt8](repeating: 0, count: 5)
        XCTAssertEqual(pread(device.fd, &buffer, 5, 0), 5)
        XCTAssertEqual(String(decoding: buffer, as: UTF8.self), "hello")
        XCTAssertEqual(pwrite(device.fd, "HELLO", 5, 0), 5)
        device.close()
        XCTAssertTrue(device.isClosed)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "HELLO")
    }

    func testMissingPathIsAnErrorNotACrash() async {
        do {
            _ = try await AuthorizedDeviceOpener().open(path: "/nonexistent/tuxflash-\(UUID().uuidString)")
            XCTFail("expected an error")
        } catch let error as OperationError {
            if case .authorizationFailed = error { return }
            XCTFail("unexpected \(error)")
        } catch {
            XCTFail("unexpected \(error)")
        }
    }
}
