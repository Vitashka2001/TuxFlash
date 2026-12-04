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
    /// Keeps the freshly written partitions from being mounted (see the end of `run`).
    private(set) var mountBlock: MountBlocker?
    /// The user cancelled during the read-back: the image is written but unverified.
    private(set) var verificationCancelled = false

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
            throw OperationError.commandFailed(L("Образ більший за флешку"))
        }
        // The image first: if it is gone or changed, the stick is still untouched.
        let imageFD = try ImageWriter.openImage(image, expectedSize: imageSize)
        defer { close(imageFD) }

        let diskUtil = DiskUtilClient(log: log)
        let access = try await ExclusiveDiskAccess.acquire(disk, log: log, diskUtil: diskUtil, onProgress: onProgress)
        defer { access.finish() }

        let fd = access.device.fd
        let sectorSize = access.device.blockSize
        guard Int64(Sector.paddedLength(Int(imageSize), multiple: sectorSize)) <= disk.sizeBytes else {
            throw OperationError.commandFailed(L("Образ більший за флешку"))
        }
        let (name, imageSize, diskSize, cancel, report) = (image.lastPathComponent, self.imageSize, disk.sizeBytes, self.cancel, onProgress)

        log.info(L("Затирання перших і останніх 1 МіБ (залишки старої GPT)"))
        log.info(L("Запис %@ (%@) → %@", name, ByteFormat.size(imageSize), disk.rawDevicePath))
        let started = Date()
        let hash = try await Task.detached(priority: .userInitiated) { () throws -> String in
            let edges = DiskWiper.edgeRanges(diskSize: diskSize)
            let prepare = ProgressThrottle(phase: L("Підготовка…"), total: edges.reduce(0) { $0 + Int64($1.count) }, report: report)
            try DiskWiper.zero(fd: fd, ranges: edges, cancel: cancel, progress: prepare.update)

            let writing = ProgressThrottle(phase: L("Запис…"), total: imageSize, report: report)
            return try ImageWriter.write(imageFD: imageFD, name: name, imageSize: imageSize, deviceFD: fd,
                                         sectorSize: sectorSize, cancel: cancel, progress: writing.update)
        }.value
        imageSHA256 = hash

        let seconds = Date().timeIntervalSince(started)
        log.info(L("Записано за %@ (%@)", ByteFormat.duration(seconds: seconds), ByteFormat.speed(bytesPerSecond: Double(imageSize) / max(seconds, 0.001))))
        log.info(L("SHA-256 образу: %@", hash))

        // Before verifying: the read-back must come from the flash, not the device's cache.
        flushDeviceCache(access.device)

        if verify {
            log.info(L("Перевірка: читання %@ з %@", ByteFormat.size(imageSize), disk.rawDevicePath))
            let verifyStarted = Date()
            do {
                try await Task.detached(priority: .userInitiated) {
                    let checking = ProgressThrottle(phase: L("Перевірка…"), total: imageSize, report: report)
                    try ImageWriter.verify(deviceFD: fd, length: imageSize, expectedSHA256: hash, sectorSize: sectorSize,
                                           cancel: cancel, progress: checking.update)
                }.value
                log.info(L("Перевірка пройдена за %@: SHA-256 збігається", ByteFormat.duration(seconds: Date().timeIntervalSince(verifyStarted))))
            } catch OperationError.cancelled {
                // The image is completely on the stick; only the check was skipped.
                verificationCancelled = true
                log.warning(L("Перевірку скасовано — образ записано повністю, але не перевірено"))
            }
        } else {
            log.info(L("Перевірку після запису вимкнено"))
        }

        // Closing the device makes macOS re-read the new partition table. The stick is
        // not ejected — it stays in the list, ready for the next job — but its fresh
        // partitions must not be mounted, so the mount block outlives the job: AppState
        // holds it until the stick is pulled out or another operation starts. The data
        // is flushed to the flash above and nothing is mounted, so it is safe to unplug.
        access.closeDevice()
        mountBlock = access.takeMountBlock()
    }

    private func flushDeviceCache(_ device: RawDevice) {
        if device.synchronizeCache() {
            log.info(L("Кеш флешки скинуто на носій"))
        } else {
            log.warning(L("Флешка не підтримує примусове скидання кешу — перед вийманням зачекайте кілька секунд"))
        }
    }
}
