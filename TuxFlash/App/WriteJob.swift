import Foundation

/// Writes an image to a disk (п.5.3).
@MainActor
final class WriteJob {
    private let disk: DiskInfo
    private let image: URL
    private let imageSize: Int64
    private let verify: Bool
    private let log: LogStore
    private let cancel: CancelToken
    private let onProgress: @MainActor (OperationProgress) -> Void

    /// SHA-256 of the image, computed while writing.
    private(set) var imageSHA256: String?

    init(disk: DiskInfo, image: URL, imageSize: Int64, verify: Bool, log: LogStore, cancel: CancelToken,
         onProgress: @escaping @MainActor (OperationProgress) -> Void) {
        self.disk = disk
        self.image = image
        self.imageSize = imageSize
        self.verify = verify
        self.log = log
        self.cancel = cancel
        self.onProgress = onProgress
    }

    func run() async throws {
        guard Sector.paddedLength(Int(imageSize)) <= disk.sizeBytes else {
            throw OperationError.commandFailed("Образ більший за флешку")
        }
        let diskUtil = DiskUtilClient(log: log)
        let access = try await ExclusiveDiskAccess.acquire(disk, log: log, diskUtil: diskUtil, onProgress: onProgress)
        defer { access.finish() }

        let fd = access.device.fd
        let (image, imageSize, diskSize, cancel, report) = (self.image, self.imageSize, disk.sizeBytes, self.cancel, onProgress)

        log.info("Затирання перших і останніх 1 МіБ (залишки старої GPT)")
        log.info("Запис \(image.lastPathComponent) (\(ByteFormat.size(imageSize))) → \(disk.rawDevicePath)")
        let started = Date()
        let hash = try await Task.detached(priority: .userInitiated) { () throws -> String in
            let edges = DiskWiper.edgeRanges(diskSize: diskSize)
            let prepare = ProgressThrottle(phase: "Підготовка…", total: edges.reduce(0) { $0 + Int64($1.count) }, report: report)
            try DiskWiper.zero(fd: fd, ranges: edges, cancel: cancel, progress: prepare.update)

            let writing = ProgressThrottle(phase: "Запис…", total: imageSize, report: report)
            return try ImageWriter.write(image: image, imageSize: imageSize, deviceFD: fd, cancel: cancel, progress: writing.update)
        }.value
        imageSHA256 = hash

        let seconds = Date().timeIntervalSince(started)
        log.info("Записано за \(ByteFormat.duration(seconds: seconds)) (\(ByteFormat.speed(bytesPerSecond: Double(imageSize) / max(seconds, 0.001))))")
        log.info("SHA-256 образу: \(hash)")

        if verify {
            log.info("Перевірка: читання \(ByteFormat.size(imageSize)) з \(disk.rawDevicePath)")
            let verifyStarted = Date()
            try await Task.detached(priority: .userInitiated) {
                let checking = ProgressThrottle(phase: "Перевірка…", total: imageSize, report: report)
                try ImageWriter.verify(deviceFD: fd, length: imageSize, expectedSHA256: hash, cancel: cancel, progress: checking.update)
            }.value
            log.info("Перевірка пройдена за \(ByteFormat.duration(seconds: Date().timeIntervalSince(verifyStarted))): SHA-256 збігається")
        } else {
            log.info("Перевірку після запису вимкнено")
        }

        // Eject while mounts are still blocked, so Finder does not grab the fresh partitions.
        access.closeDevice()
        onProgress(OperationProgress(phase: "Вилучення флешки…", fraction: 1))
        await diskUtil.eject(disk)
        access.releaseMounts()
    }
}
