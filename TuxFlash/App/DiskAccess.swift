import Foundation

/// Raw read/write access to a whole disk for the duration of an operation:
/// unmounted, protected from re-mounting, opened through authopen (п.5.3, кроки 3–5).
@MainActor
final class ExclusiveDiskAccess {
    let device: RawDevice
    private var blocker: MountBlocker?

    private init(device: RawDevice, blocker: MountBlocker?) {
        self.device = device
        self.blocker = blocker
    }

    static func acquire(
        _ disk: DiskInfo,
        log: LogStore,
        diskUtil: DiskUtilClient,
        onProgress: @MainActor (OperationProgress) -> Void
    ) async throws -> ExclusiveDiskAccess {
        // Block first, so nothing re-mounts between unmount and open.
        let blocker = MountBlocker(bsdName: disk.bsdName)
        if blocker == nil { log.warning(L("Не вдалося заблокувати автомонтування")) }

        do {
            try checkIdentity(of: disk, log: log)
            onProgress(OperationProgress(phase: L("Відмонтування…"), fraction: nil))
            try await diskUtil.unmountDisk(disk)

            onProgress(OperationProgress(phase: L("Очікування авторизації…"), fraction: nil))
            log.info(L("authopen: відкриття %@", disk.rawDevicePath))
            let device = try await AuthorizedDeviceOpener().open(bsdName: disk.bsdName)
            // The password prompt can stay open for minutes: make sure the name still
            // means the confirmed stick before a single byte is written.
            do {
                try checkIdentity(of: disk, log: log)
                if let capacity = device.capacity, capacity != disk.sizeBytes {
                    log.error(L("Відкритий пристрій має інший розмір (%@ замість %@)", capacity, disk.sizeBytes))
                    throw OperationError.diskChanged
                }
            } catch {
                device.close()
                throw error
            }
            device.disableCache()
            log.info(L("Доступ до %@ отримано (блок %@ байт)", disk.rawDevicePath, device.blockSize))
            return ExclusiveDiskAccess(device: device, blocker: blocker)
        } catch {
            blocker?.release()
            throw error
        }
    }

    private static func checkIdentity(of disk: DiskInfo, log: LogStore) throws {
        do {
            try DiskIdentity.check(disk)
        } catch {
            log.error(L("Під іменем %@ тепер інший пристрій — операцію зупинено, нічого не записано", disk.bsdName))
            throw error
        }
    }

    /// Closes the descriptor; mounts stay blocked until `releaseMounts()`.
    func closeDevice() { device.close() }

    func releaseMounts() { blocker?.release() }

    /// Hands the mount block over to the caller, who keeps it as long as the stick
    /// should stay unmounted; `finish()` then no longer releases it.
    func takeMountBlock() -> MountBlocker? {
        defer { blocker = nil }
        return blocker
    }

    /// Closes everything; safe to call more than once.
    func finish() {
        closeDevice()
        releaseMounts()
    }
}

/// Turns raw byte counters from a background I/O loop into throttled
/// `OperationProgress` updates on the main actor. Use from one thread only.
final class ProgressThrottle {
    private let phase: String
    private let total: Int64
    private let report: @MainActor (OperationProgress) -> Void
    private let start = ProcessInfo.processInfo.systemUptime
    private var meter = ThroughputMeter()
    private var lastReport = -Double.infinity

    init(phase: String, total: Int64, report: @escaping @MainActor (OperationProgress) -> Void) {
        self.phase = phase
        self.total = total
        self.report = report
    }

    func update(_ done: Int64) {
        let now = ProcessInfo.processInfo.systemUptime
        meter.add(bytes: done, at: now - start)
        guard now - lastReport >= 0.2 || done >= total else { return }
        lastReport = now
        let snapshot = OperationProgress(
            phase: phase,
            fraction: Double(done) / Double(max(total, 1)),
            detail: meter.detail(done: done, total: total),
            isCancellable: true
        )
        let report = self.report
        Task { @MainActor in report(snapshot) }
    }
}
