import Foundation

/// Progress snapshot published to the status bar.
struct OperationProgress: Equatable {
    var phase: String
    /// nil → indeterminate.
    var fraction: Double?
    var detail: String = ""
    var isCancellable: Bool = false
}

/// Formats a disk (п.6): optional zero-fill through authopen, then `diskutil eraseDisk`.
@MainActor
final class FormatJob {
    enum Kind {
        case format(fileSystem: FileSystem, scheme: PartitionScheme, label: String, quick: Bool)
        /// «Відновити флешку»: wipe both edges, then FAT32 / MBR / `USB`.
        case restore
    }

    private let disk: DiskInfo
    private let kind: Kind
    private let log: LogStore
    private let cancel: CancelToken
    private let onProgress: @MainActor (OperationProgress) -> Void

    init(disk: DiskInfo, kind: Kind, log: LogStore, cancel: CancelToken,
         onProgress: @escaping @MainActor (OperationProgress) -> Void) {
        self.disk = disk
        self.kind = kind
        self.log = log
        self.cancel = cancel
        self.onProgress = onProgress
    }

    func run() async throws {
        let diskUtil = DiskUtilClient(log: log)
        let fileSystem: FileSystem, scheme: PartitionScheme, label: String
        let wipe: [Range<Int64>]

        switch kind {
        case let .format(fs, sch, lbl, quick):
            (fileSystem, scheme, label) = (fs, sch, lbl)
            wipe = quick ? [] : [0..<disk.sizeBytes]
        case .restore:
            (fileSystem, scheme, label) = (.fat32, .mbr, VolumeLabel.defaultLabel)
            wipe = DiskWiper.edgeRanges(diskSize: disk.sizeBytes)
        }

        if !wipe.isEmpty {
            try await zeroFill(wipe, diskUtil: diskUtil)
        }
        if cancel.isCancelled { throw OperationError.cancelled }

        onProgress(OperationProgress(phase: "Форматування…", fraction: nil))
        try await diskUtil.eraseDisk(disk, fileSystem: fileSystem, label: label, scheme: scheme) { [onProgress] line in
            onProgress(OperationProgress(phase: "Форматування…", fraction: nil, detail: line))
        }
        log.info("Відформатовано \(disk.bsdName): \(fileSystem.title), \(scheme.title), мітка «\(label)»")
    }

    private func zeroFill(_ ranges: [Range<Int64>], diskUtil: DiskUtilClient) async throws {
        onProgress(OperationProgress(phase: "Відмонтування…", fraction: nil))
        try await diskUtil.unmountDisk(disk)

        let blocker = MountBlocker(bsdName: disk.bsdName)
        if blocker == nil { log.warning("Не вдалося заблокувати автомонтування") }
        defer { blocker?.release() }

        onProgress(OperationProgress(phase: "Очікування авторизації…", fraction: nil))
        log.info("authopen: відкриття \(disk.rawDevicePath)")
        let device = try await AuthorizedDeviceOpener().open(bsdName: disk.bsdName)
        defer { device.close() }
        device.disableCache()
        log.info("Доступ до \(disk.rawDevicePath) отримано")

        let total = ranges.reduce(Int64(0)) { $0 + Int64($1.count) }
        let phase = total == disk.sizeBytes ? "Затирання нулями…" : "Затирання таблиць розділів…"
        log.info("\(phase) \(ByteFormat.size(total))")

        let fd = device.fd
        let cancel = self.cancel
        let report = onProgress
        try await Task.detached(priority: .userInitiated) {
            var meter = ThroughputMeter()
            var lastReport = 0.0
            let start = ProcessInfo.processInfo.systemUptime
            try DiskWiper.zero(fd: fd, ranges: ranges, cancel: cancel) { written in
                let now = ProcessInfo.processInfo.systemUptime
                meter.add(bytes: written, at: now - start)
                guard now - lastReport >= 0.2 || written == total else { return }
                lastReport = now
                let snapshot = OperationProgress(
                    phase: phase,
                    fraction: Double(written) / Double(max(total, 1)),
                    detail: meter.detail(done: written, total: total),
                    isCancellable: true
                )
                Task { @MainActor in report(snapshot) }
            }
            if fsync(fd) != 0 { throw OperationError.io(.write, offset: 0, errno: errno) }
        }.value
    }
}
