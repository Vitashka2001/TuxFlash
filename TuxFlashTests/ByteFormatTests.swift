import XCTest
@testable import TuxFlash

final class ByteFormatTests: XCTestCase {
    func testSizes() {
        XCTAssertEqual(ByteFormat.size(0), "0 Б")
        XCTAssertEqual(ByteFormat.size(512), "512 Б")
        XCTAssertEqual(ByteFormat.size(1536), "1,5 КБ")
        XCTAssertEqual(ByteFormat.size(32_000_000_000), "29,8 ГБ")
        XCTAssertEqual(ByteFormat.size(2_000_398_934_016), "1,8 ТБ")
    }

    func testSpeeds() {
        XCTAssertEqual(ByteFormat.speed(bytesPerSecond: 34 * 1024 * 1024), "34 МБ/с")
        XCTAssertEqual(ByteFormat.speed(bytesPerSecond: 2.5 * 1024 * 1024), "2,5 МБ/с")
    }

    func testDurations() {
        XCTAssertEqual(ByteFormat.duration(seconds: 32), "0:32")
        XCTAssertEqual(ByteFormat.duration(seconds: 3723), "1:02:03")
        XCTAssertEqual(ByteFormat.duration(seconds: -5), "0:00")
    }
}
