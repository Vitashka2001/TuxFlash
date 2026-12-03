import Foundation

/// An open raw device. The descriptor is closed exactly once (`close()` or deinit).
final class RawDevice {
    let fd: Int32
    let path: String
    private(set) var isClosed = false

    init(fd: Int32, path: String) {
        self.fd = fd
        self.path = path
    }

    /// Bypass the unified buffer cache, as recommended for raw imaging.
    func disableCache() {
        _ = fcntl(fd, F_NOCACHE, 1)
    }

    func synchronize() throws {
        if fsync(fd) != 0 {
            throw OperationError.io(.write, offset: 0, errno: errno)
        }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        Darwin.close(fd)
    }

    deinit { close() }
}

/// Opens `/dev/rdiskN` for read/write through `/usr/libexec/authopen`, which
/// shows the system authorization prompt and hands the descriptor back over a
/// UNIX socket (SCM_RIGHTS). No privileged helper, no sudo.
final class AuthorizedDeviceOpener {
    static let authopenPath = "/usr/libexec/authopen"

    func open(bsdName: String) async throws -> RawDevice {
        try await open(path: "/dev/r\(bsdName)")
    }

    /// Any path works; only the raw disk node actually needs the prompt.
    func open(path: String) async throws -> RawDevice {
        try await Task.detached(priority: .userInitiated) {
            try Self.openBlocking(path: path)
        }.value
    }

    private static func openBlocking(path: String) throws -> RawDevice {
        var fds: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0 else {
            throw OperationError.authorizationFailed("socketpair: \(String(cString: strerror(errno)))")
        }
        let (parentEnd, childEnd) = (fds[0], fds[1])
        defer { Darwin.close(parentEnd) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: authopenPath)
        process.arguments = ["-stdoutpipe", "-o", String(O_RDWR), path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle(fileDescriptor: childEnd, closeOnDealloc: false)
        let stderrPipe = Pipe()
        process.standardError = stderrPipe

        do {
            try process.run()
        } catch {
            Darwin.close(childEnd)
            throw OperationError.authorizationFailed("authopen: \(error.localizedDescription)")
        }
        // Only the child keeps the write end; recvmsg then sees EOF if authopen exits without a descriptor.
        Darwin.close(childEnd)

        let received = receiveDescriptor(from: parentEnd)
        process.waitUntilExit()
        let stderr = String(decoding: stderrPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let fd = received {
            if process.terminationStatus == 0 {
                return RawDevice(fd: fd, path: path)
            }
            Darwin.close(fd)
        }
        throw classifyFailure(status: process.terminationStatus, stderr: stderr)
    }

    /// authopen prints nothing (or a "canceled" note) when the user dismisses the
    /// prompt, and an `open:` error when the device itself cannot be opened.
    static func classifyFailure(status: Int32, stderr: String) -> OperationError {
        if stderr.isEmpty || stderr.localizedCaseInsensitiveContains("cancel") || stderr.contains("-60006") {
            return .authorizationCancelled
        }
        if stderr.localizedCaseInsensitiveContains("read-only") {
            return .writeProtected
        }
        if stderr.localizedCaseInsensitiveContains("busy") {
            return .unmountFailed(stderr)
        }
        return .authorizationFailed(stderr)
    }

    // MARK: SCM_RIGHTS

    /// Darwin aligns control messages to 4 bytes (`__DARWIN_ALIGN32`).
    private static func cmsgAlign(_ length: Int) -> Int {
        (length + MemoryLayout<UInt32>.size - 1) & ~(MemoryLayout<UInt32>.size - 1)
    }

    private static func receiveDescriptor(from socket: Int32) -> Int32? {
        let headerSize = cmsgAlign(MemoryLayout<cmsghdr>.size)
        let controlSize = headerSize + cmsgAlign(MemoryLayout<Int32>.size) // CMSG_SPACE(sizeof(int))
        let dataSize = 64

        let control = UnsafeMutableRawPointer.allocate(byteCount: controlSize, alignment: MemoryLayout<cmsghdr>.alignment)
        let data = UnsafeMutableRawPointer.allocate(byteCount: dataSize, alignment: 1)
        defer {
            control.deallocate()
            data.deallocate()
        }
        control.initializeMemory(as: UInt8.self, repeating: 0, count: controlSize)

        var iov = iovec(iov_base: data, iov_len: dataSize)
        return withUnsafeMutablePointer(to: &iov) { iovPointer -> Int32? in
            var message = msghdr(
                msg_name: nil, msg_namelen: 0,
                msg_iov: iovPointer, msg_iovlen: 1,
                msg_control: control, msg_controllen: socklen_t(controlSize),
                msg_flags: 0
            )
            var count: Int
            repeat {
                count = recvmsg(socket, &message, 0)
            } while count < 0 && errno == EINTR

            guard count >= 0, Int(message.msg_controllen) >= headerSize + MemoryLayout<Int32>.size else { return nil }
            let header = control.load(as: cmsghdr.self)
            guard header.cmsg_level == SOL_SOCKET, header.cmsg_type == SCM_RIGHTS else { return nil }
            let fd = control.load(fromByteOffset: headerSize, as: Int32.self)
            return fd >= 0 ? fd : nil
        }
    }
}
