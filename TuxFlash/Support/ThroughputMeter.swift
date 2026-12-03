import Foundation

/// Transfer speed as a moving average over the last few seconds, plus ETA.
struct ThroughputMeter {
    /// Width of the averaging window, in seconds.
    let window: TimeInterval

    private var samples: [(time: TimeInterval, bytes: Int64)] = []

    init(window: TimeInterval = 3) {
        self.window = window
    }

    /// Records that `bytes` in total have been transferred at `time` (monotonic seconds).
    mutating func add(bytes: Int64, at time: TimeInterval) {
        samples.append((time, bytes))
        // Keep one sample older than the window so the span stays ≥ window.
        while samples.count > 2, samples[1].time <= time - window {
            samples.removeFirst()
        }
    }

    mutating func reset() { samples.removeAll() }

    /// nil until there is at least half a second of data.
    var bytesPerSecond: Double? {
        guard let first = samples.first, let last = samples.last else { return nil }
        let span = last.time - first.time
        guard span >= 0.5 else { return nil }
        return Double(last.bytes - first.bytes) / span
    }

    func secondsRemaining(totalBytes: Int64) -> TimeInterval? {
        guard let speed = bytesPerSecond, speed > 0, let done = samples.last?.bytes else { return nil }
        return Double(max(totalBytes - done, 0)) / speed
    }

    /// `1,8 ГБ / 2,9 ГБ · 34 МБ/с · залишилось ~0:32`
    func detail(done: Int64, total: Int64) -> String {
        var parts = ["\(ByteFormat.size(done)) / \(ByteFormat.size(total))"]
        if let speed = bytesPerSecond {
            parts.append(ByteFormat.speed(bytesPerSecond: speed))
        }
        if let eta = secondsRemaining(totalBytes: total) {
            parts.append(L("залишилось ~%@", ByteFormat.duration(seconds: eta)))
        }
        return parts.joined(separator: " · ")
    }
}
