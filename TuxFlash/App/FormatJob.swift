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

        onProgress(OperationProgress(phase: L("Форматування…"), fraction: nil))
        do {
            try DiskIdentity.check(disk)
            try await diskUtil.eraseDisk(disk, fileSystem: fileSystem, label: label, scheme: scheme) { [onProgress] line in
                onProgress(OperationProgress(phase: L("Форматування…"), fraction: nil, detail: line))
            }
        } catch OperationError.authorizationCancelled where !wipe.isEmpty {
            // The stick is already wiped: dismissing the administrator prompt must not
            // end silently — say the stick needs formatting.
            throw OperationError.cancelled
        }
        log.info(L("Відформатовано %@: %@, %@, мітка «%@»", disk.bsdName, fileSystem.title, scheme.title, label))
    }

    private func zeroFill(_ ranges: [Range<Int64>], diskUtil: DiskUtilClient) async throws {
        let access = try await ExclusiveDiskAccess.acquire(disk, log: log, diskUtil: diskUtil, onProgress: onProgress)
        defer { access.finish() }

        let total = ranges.reduce(Int64(0)) { $0 + Int64($1.count) }
        let phase = total == disk.sizeBytes ? L("Затирання нулями…") : L("Затирання таблиць розділів…")
        log.info("\(phase) \(ByteFormat.size(total))")

        let (fd, cancel, report) = (access.device.fd, self.cancel, onProgress)
        try await Task.detached(priority: .userInitiated) {
            let throttle = ProgressThrottle(phase: phase, total: total, report: report)
            try DiskWiper.zero(fd: fd, ranges: ranges, cancel: cancel, progress: throttle.update)
            if fsync(fd) != 0 { throw OperationError.io(.write, offset: 0, errno: errno) }
        }.value
        access.device.synchronizeCache()
    }
}
