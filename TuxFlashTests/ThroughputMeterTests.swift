import XCTest
@testable import TuxFlash

final class ThroughputMeterTests: XCTestCase {
    private let mib: Int64 = 1024 * 1024

    func testNoSpeedUntilHalfSecond() {
        var meter = ThroughputMeter()
        meter.add(bytes: 0, at: 0)
        meter.add(bytes: 4 * mib, at: 0.2)
        XCTAssertNil(meter.bytesPerSecond)
        XCTAssertNil(meter.secondsRemaining(totalBytes: 100 * mib))
    }

    func testSteadySpeedAndETA() throws {
        var meter = ThroughputMeter()
        for second in 0...10 {
            meter.add(bytes: Int64(second) * 20 * mib, at: Double(second))
        }
        XCTAssertEqual(try XCTUnwrap(meter.bytesPerSecond), Double(20 * mib), accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(meter.secondsRemaining(totalBytes: 300 * mib)), 5, accuracy: 0.01)
    }

    func testMovingAverageForgetsOldSamples() throws {
        var meter = ThroughputMeter(window: 3)
        // 10 s at 100 MiB/s (cache), then the stick slows to 10 MiB/s.
        var bytes: Int64 = 0
        for t in 0...10 { bytes = Int64(t) * 100 * mib; meter.add(bytes: bytes, at: Double(t)) }
        for t in 11...20 { bytes += 10 * mib; meter.add(bytes: bytes, at: Double(t)) }
        XCTAssertEqual(try XCTUnwrap(meter.bytesPerSecond), Double(10 * mib), accuracy: 1)
    }

    func testDetailLine() {
        var meter = ThroughputMeter()
        meter.add(bytes: 0, at: 0)
        meter.add(bytes: 34 * mib, at: 1)
        let total = 34 * mib + 32 * 34 * mib
        XCTAssertEqual(meter.detail(done: 34 * mib, total: total), "34,0 МБ / 1,1 ГБ · 34 МБ/с · залишилось ~0:32")
    }
}
