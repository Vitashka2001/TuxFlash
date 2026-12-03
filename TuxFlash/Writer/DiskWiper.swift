import Foundation

/// Writes zeros over parts of a raw device.
enum DiskWiper {
    static let blockSize = 4 * 1024 * 1024
    static let edgeSize: Int64 = 1024 * 1024

    /// First and last MiB of the disk — MBR, primary GPT and the backup GPT
    /// header at the very end. Merged into one range on tiny disks.
    static func edgeRanges(diskSize: Int64, edge: Int64 = edgeSize) -> [Range<Int64>] {
        guard diskSize > 0 else { return [] }
        if diskSize <= edge * 2 { return [0..<diskSize] }
        return [0..<edge, (diskSize - edge)..<diskSize]
    }

    /// Zero-fills `ranges` (offsets must be sector-aligned). Blocking; call off
    /// the main thread. `progress` gets the cumulative number of bytes written.
    static func zero(
        fd: Int32,
        ranges: [Range<Int64>],
        cancel: CancelToken,
        progress: (Int64) -> Void
    ) throws {
        var raw: UnsafeMutableRawPointer?
        guard posix_memalign(&raw, Int(getpagesize()), blockSize) == 0, let buffer = raw else {
            throw OperationError.commandFailed("Не вдалося виділити буфер пам'яті")
        }
        defer { free(buffer) }
        memset(buffer, 0, blockSize)

        var written: Int64 = 0
        for range in ranges {
            for block in BlockPlan(range: range, blockSize: blockSize) {
                if cancel.isCancelled { throw OperationError.cancelled }
                try writeFully(fd: fd, buffer: buffer, length: Int(block.count), offset: block.lowerBound)
                written += Int64(block.count)
                progress(written)
            }
        }
    }

    /// `pwrite` until the whole block is on the device, retrying short writes and EINTR.
    static func writeFully(fd: Int32, buffer: UnsafeRawPointer, length: Int, offset: Int64) throws {
        var done = 0
        while done < length {
            let n = pwrite(fd, buffer + done, length - done, off_t(offset) + off_t(done))
            if n < 0 {
                if errno == EINTR { continue }
                throw OperationError.io(.write, offset: offset + Int64(done), errno: errno)
            }
            if n == 0 {
                throw OperationError.io(.write, offset: offset + Int64(done), errno: EIO)
            }
            done += n
        }
    }
}
