import Foundation

/// Splits a byte range into consecutive blocks of at most `blockSize` bytes.
struct BlockPlan: Sequence {
    let range: Range<Int64>
    let blockSize: Int

    init(range: Range<Int64>, blockSize: Int) {
        precondition(blockSize > 0)
        self.range = range
        self.blockSize = blockSize
    }

    init(totalBytes: Int64, blockSize: Int) {
        self.init(range: 0..<Swift.max(totalBytes, 0), blockSize: blockSize)
    }

    func makeIterator() -> AnyIterator<Range<Int64>> {
        var offset = range.lowerBound
        let end = range.upperBound
        let step = Int64(blockSize)
        return AnyIterator {
            guard offset < end else { return nil }
            let next = Swift.min(offset + step, end)
            defer { offset = next }
            return offset..<next
        }
    }

    var blockCount: Int {
        Int((Int64(range.count) + Int64(blockSize) - 1) / Int64(blockSize))
    }
}

enum Sector {
    static let size = 512

    /// Length rounded up to a whole number of sectors (raw devices reject partial sectors).
    static func paddedLength(_ length: Int, multiple: Int = Sector.size) -> Int {
        guard length > 0 else { return 0 }
        return (length + multiple - 1) / multiple * multiple
    }
}
