import Foundation

/// Byte-for-byte image writing to an already opened raw device (п.5.3, кроки 6–8).
/// Blocking: run off the main thread.
enum ImageWriter {
    static let blockSize = 4 * 1024 * 1024

    /// Opens the image for reading and checks it still has the size it had when it
    /// was chosen. Done before the stick is touched, so a moved, deleted or replaced
    /// file never costs the stick its partition table.
    static func openImage(_ image: URL, expectedSize: Int64) throws -> Int32 {
        let fd = open(image.path, O_RDONLY)
        guard fd >= 0 else {
            throw OperationError.imageRead("\(image.lastPathComponent): \(String(cString: strerror(errno)))")
        }
        var info = stat()
        guard fstat(fd, &info) == 0, Int64(info.st_size) == expectedSize else {
            close(fd)
            throw OperationError.imageRead(L("%@: файл змінився після вибору — оберіть його ще раз", image.lastPathComponent))
        }
        _ = fcntl(fd, F_NOCACHE, 1)
        return fd
    }

    /// Writes `imageSize` bytes of `image` to `deviceFD` from offset 0. The last
    /// block is zero-padded to a whole device block (`sectorSize`). Returns the
    /// image's SHA-256, computed on the fly. `progress` gets cumulative image bytes written.
    static func write(
        image: URL,
        imageSize: Int64,
        deviceFD: Int32,
        sectorSize: Int = Sector.size,
        cancel: CancelToken,
        progress: (Int64) -> Void
    ) throws -> String {
        let imageFD = try openImage(image, expectedSize: imageSize)
        defer { close(imageFD) }
        return try write(imageFD: imageFD, name: image.lastPathComponent, imageSize: imageSize, deviceFD: deviceFD,
                         sectorSize: sectorSize, cancel: cancel, progress: progress)
    }

    /// Same, from an image already opened with `openImage` (the caller closes it).
    static func write(
        imageFD: Int32,
        name: String,
        imageSize: Int64,
        deviceFD: Int32,
        sectorSize: Int = Sector.size,
        cancel: CancelToken,
        progress: (Int64) -> Void
    ) throws -> String {

        let buffer = try AlignedBuffer(size: blockSize)
        var hash = SHA256Stream()
        var written: Int64 = 0

        for block in BlockPlan(totalBytes: imageSize, blockSize: blockSize) {
            if cancel.isCancelled { throw OperationError.cancelled }
            let length = Int(block.count)
            try readImage(fd: imageFD, into: buffer.pointer, length: length, offset: block.lowerBound, name: name)
            hash.update(UnsafeRawBufferPointer(start: buffer.pointer, count: length))

            let padded = Sector.paddedLength(length, multiple: sectorSize)
            if padded > length {
                memset(buffer.pointer + length, 0, padded - length)
            }
            try DiskWiper.writeFully(fd: deviceFD, buffer: buffer.pointer, length: padded, offset: block.lowerBound)
            written += Int64(length)
            progress(written)
        }
        if fsync(deviceFD) != 0 {
            throw OperationError.io(.write, offset: written, errno: errno)
        }
        return hash.finalizeHex()
    }

    /// Reads `length` bytes back from the device (п.5.3, крок 9) and compares their
    /// SHA-256 with `expectedSHA256`. Reads are sector-padded; only the image bytes are hashed.
    static func verify(
        deviceFD: Int32,
        length: Int64,
        expectedSHA256: String,
        sectorSize: Int = Sector.size,
        cancel: CancelToken,
        progress: (Int64) -> Void
    ) throws {
        let buffer = try AlignedBuffer(size: blockSize)
        var hash = SHA256Stream()
        var verified: Int64 = 0

        for block in BlockPlan(totalBytes: length, blockSize: blockSize) {
            if cancel.isCancelled { throw OperationError.cancelled }
            let count = Int(block.count)
            try readDevice(fd: deviceFD, into: buffer.pointer, length: Sector.paddedLength(count, multiple: sectorSize), offset: block.lowerBound)
            hash.update(UnsafeRawBufferPointer(start: buffer.pointer, count: count))
            verified += Int64(count)
            progress(verified)
        }
        guard hash.finalizeHex() == expectedSHA256.lowercased() else {
            throw OperationError.verificationFailed
        }
    }

    static func readDevice(fd: Int32, into buffer: UnsafeMutableRawPointer, length: Int, offset: Int64) throws {
        var done = 0
        while done < length {
            let n = pread(fd, buffer + done, length - done, off_t(offset) + off_t(done))
            if n < 0 {
                if errno == EINTR { continue }
                throw OperationError.io(.read, offset: offset + Int64(done), errno: errno)
            }
            if n == 0 {
                // The device ended early: it is smaller than it claims.
                throw OperationError.verificationFailed
            }
            done += n
        }
    }

    /// Reads exactly `length` bytes of the image; a short file is an error (it changed on disk).
    static func readImage(fd: Int32, into buffer: UnsafeMutableRawPointer, length: Int, offset: Int64, name: String) throws {
        var done = 0
        while done < length {
            let n = pread(fd, buffer + done, length - done, off_t(offset) + off_t(done))
            if n < 0 {
                if errno == EINTR { continue }
                throw OperationError.imageRead("\(name): \(String(cString: strerror(errno)))")
            }
            if n == 0 {
                throw OperationError.imageRead(L("%@: файл коротший, ніж очікувалось (змінився під час запису?)", name))
            }
            done += n
        }
    }
}

/// Page-aligned scratch buffer (`posix_memalign`), as raw devices with F_NOCACHE prefer.
final class AlignedBuffer {
    let pointer: UnsafeMutableRawPointer
    let size: Int

    init(size: Int) throws {
        var raw: UnsafeMutableRawPointer?
        guard posix_memalign(&raw, Int(getpagesize()), size) == 0, let raw else {
            throw OperationError.commandFailed(L("Не вдалося виділити буфер пам'яті"))
        }
        self.pointer = raw
        self.size = size
    }

    deinit { free(pointer) }
}
