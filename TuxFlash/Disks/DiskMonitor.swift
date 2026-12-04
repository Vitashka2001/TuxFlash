import Foundation
import DiskArbitration

// MARK: - Filter (pure, unit-tested)

/// Why a disk is not offered as a target.
enum DiskRejection: Error, Equatable {
    case missingBSDName
    case notWholeDisk
    case internalDisk
    case virtualDisk
    case apfsContainer
    case systemDisk
    case noMedia
}

/// Decides, from a `DADiskCopyDescription` dictionary, whether a disk may be
/// shown in the device list. Safety first: anything unknown is rejected.
enum DiskFilter {
    /// Disks above this size are hidden unless «Показувати великі диски» is on.
    /// 256 GiB, so that a "256 GB" stick (~238 GiB) is still shown.
    static let largeDiskThreshold: Int64 = 256 * 1024 * 1024 * 1024

    /// Partition type GUID of an APFS container (used as media content hint).
    static let apfsContainerContent = "EF57347C-0000-11AA-AA11-00306543ECAC"

    private enum Key {
        static let bsdName = kDADiskDescriptionMediaBSDNameKey as String
        static let whole = kDADiskDescriptionMediaWholeKey as String
        static let `internal` = kDADiskDescriptionDeviceInternalKey as String
        static let removable = kDADiskDescriptionMediaRemovableKey as String
        static let ejectable = kDADiskDescriptionMediaEjectableKey as String
        static let writable = kDADiskDescriptionMediaWritableKey as String
        static let size = kDADiskDescriptionMediaSizeKey as String
        static let content = kDADiskDescriptionMediaContentKey as String
        static let mediaName = kDADiskDescriptionMediaNameKey as String
        static let model = kDADiskDescriptionDeviceModelKey as String
        static let vendor = kDADiskDescriptionDeviceVendorKey as String
        static let busProtocol = kDADiskDescriptionDeviceProtocolKey as String
        static let devicePath = kDADiskDescriptionDevicePathKey as String
    }

    static func evaluate(
        _ description: [String: Any],
        protectedDisks: Set<String>
    ) -> Result<DiskInfo, DiskRejection> {
        guard let bsdName = description[Key.bsdName] as? String, !bsdName.isEmpty else {
            return .failure(.missingBSDName)
        }
        guard description[Key.whole] as? Bool == true else {
            return .failure(.notWholeDisk)
        }
        if protectedDisks.contains(bsdName) {
            return .failure(.systemDisk)
        }

        let model = trimmed(description[Key.model])
        let vendor = trimmed(description[Key.vendor])
        let busProtocol = trimmed(description[Key.busProtocol])
        let mediaName = trimmed(description[Key.mediaName])
        let content = trimmed(description[Key.content])
        let devicePath = trimmed(description[Key.devicePath])

        if model == "Disk Image" || busProtocol == "Virtual Interface" || mediaName.contains("Disk Image") {
            return .failure(.virtualDisk)
        }
        if content.uppercased() == apfsContainerContent
            || mediaName == "AppleAPFSMedia"
            || devicePath.contains("AppleAPFSContainerScheme") {
            return .failure(.apfsContainer)
        }

        let isRemovable = description[Key.removable] as? Bool == true
        let isEjectable = description[Key.ejectable] as? Bool == true
        switch description[Key.internal] as? Bool {
        case false?:
            break
        case true?:
            // Built-in card readers report "internal", but their media is
            // removable and ejectable; a built-in SSD is neither.
            guard isRemovable && isEjectable else { return .failure(.internalDisk) }
        case nil:
            return .failure(.internalDisk) // unknown location: do not risk it
        }

        guard let size = (description[Key.size] as? NSNumber)?.int64Value, size > 0 else {
            return .failure(.noMedia)
        }

        return .success(DiskInfo(
            bsdName: bsdName,
            vendor: vendor,
            model: model,
            sizeBytes: size,
            isWritable: description[Key.writable] as? Bool ?? false,
            isRemovable: isRemovable,
            busProtocol: busProtocol
        ))
    }

    /// Applies the «large disks» switch and sorts by BSD unit number.
    static func visible(_ disks: [DiskInfo], showLargeDisks: Bool) -> [DiskInfo] {
        disks
            .filter { showLargeDisks || $0.sizeBytes <= largeDiskThreshold }
            .sorted { unitNumber($0.bsdName) < unitNumber($1.bsdName) }
    }

    private static func unitNumber(_ bsdName: String) -> Int {
        Int(bsdName.dropFirst(4).prefix { $0.isNumber }) ?? Int.max
    }

    private static func trimmed(_ value: Any?) -> String {
        (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

// MARK: - Live monitor

/// Tracks external whole disks via DiskArbitration and reports every change.
@MainActor
final class DiskMonitor {
    /// All acceptable disks, including large ones (the UI applies the size switch).
    private(set) var disks: [DiskInfo] = []

    /// Called on the main actor after every change of `disks`.
    var onChange: (([DiskInfo]) -> Void)?
    /// Called on the main actor when a partition appears, disappears, mounts or unmounts.
    var onPartitionsChange: (() -> Void)?

    private let log: LogStore
    private let protectedDisks: Set<String>
    private var session: DASession?
    private var byName: [String: DiskInfo] = [:]
    /// Partitions (and whole-disk file systems) by their own BSD name.
    private var partitionsByName: [String: PartitionInfo] = [:]

    init(log: LogStore) {
        self.log = log
        self.protectedDisks = SystemDisk.protectedWholeDisks()
        log.info(L("Системні диски (приховані): %@", protectedDisks.sorted().joined(separator: ", ")))
    }

    func start() {
        guard session == nil else { return }
        guard let session = DASessionCreate(kCFAllocatorDefault) else {
            log.error(L("Не вдалося створити сесію DiskArbitration"))
            return
        }
        self.session = session

        let context = Unmanaged.passUnretained(self).toOpaque()
        // Whole disks are the targets; their partitions only feed the usage bar.
        DARegisterDiskAppearedCallback(session, nil, { disk, context in
            guard let context else { return }
            let monitor = Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.update(disk) }
        }, context)

        DARegisterDiskDisappearedCallback(session, nil, { disk, context in
            guard let context else { return }
            let monitor = Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.remove(disk) }
        }, context)

        DARegisterDiskDescriptionChangedCallback(session, nil, nil, { disk, _, context in
            guard let context else { return }
            let monitor = Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.update(disk) }
        }, context)

        DASessionSetDispatchQueue(session, DispatchQueue.main)
    }

    /// Current description of a disk by BSD name, for the pre-start re-check.
    func currentInfo(bsdName: String) -> DiskInfo? { byName[bsdName] }

    /// Partitions of a whole disk, or the file system written straight onto it.
    func partitions(of wholeDisk: String) -> [PartitionInfo] {
        partitionsByName.values.filter { MountBlocker.belongs($0.bsdName, to: wholeDisk) }
    }

    private func update(_ disk: DADisk) {
        guard let description = DADiskCopyDescription(disk) as? [String: Any] else { return }
        let raw = Self.debugTreatingImagesAsSticks(description)
        let bsdName = Self.bsdName(of: disk)
        updatePartition(bsdName: bsdName, raw)
        guard raw[kDADiskDescriptionMediaWholeKey as String] as? Bool == true else { return }

        switch DiskFilter.evaluate(raw, protectedDisks: protectedDisks) {
        case .success(var info):
            info.mediaID = DiskIdentity.mediaID(of: disk)
            let previous = byName.updateValue(info, forKey: info.bsdName)
            if previous == nil {
                log.info(L("Підключено: %@", info.displayName))
            } else if previous != info {
                log.info(L("Змінено: %@", info.displayName))
            } else {
                return
            }
        case .failure:
            guard let bsdName, byName.removeValue(forKey: bsdName) != nil else { return }
        }
        publish()
    }

    private func remove(_ disk: DADisk) {
        guard let bsdName = Self.bsdName(of: disk) else { return }
        if partitionsByName.removeValue(forKey: bsdName) != nil { onPartitionsChange?() }
        guard let info = byName.removeValue(forKey: bsdName) else { return }
        log.info(L("Від'єднано: %@", info.displayName))
        publish()
    }

    /// A partition, or a whole disk that carries a file system itself (no partition table).
    private func updatePartition(bsdName: String?, _ raw: [String: Any]) {
        guard let bsdName else { return }
        let isWhole = raw[kDADiskDescriptionMediaWholeKey as String] as? Bool == true
        let kind = raw[kDADiskDescriptionVolumeKindKey as String] as? String
        let info: PartitionInfo?
        if isWhole && (kind ?? "").isEmpty {
            info = nil
        } else {
            info = PartitionInfo(
                bsdName: bsdName,
                sizeBytes: (raw[kDADiskDescriptionMediaSizeKey as String] as? NSNumber)?.int64Value ?? 0,
                volumeName: raw[kDADiskDescriptionVolumeNameKey as String] as? String,
                volumeKind: kind,
                volumeType: raw[kDADiskDescriptionVolumeTypeKey as String] as? String,
                content: raw[kDADiskDescriptionMediaContentKey as String] as? String,
                mediaName: raw[kDADiskDescriptionMediaNameKey as String] as? String,
                mountPath: raw[kDADiskDescriptionVolumePathKey as String] as? URL
            )
        }
        guard partitionsByName[bsdName] != info else { return }
        partitionsByName[bsdName] = info
        onPartitionsChange?()
    }

    /// Debug builds, TUXFLASH_DEBUG_DISK_IMAGES=1: attached disk images (`hdiutil attach`)
    /// are listed as USB sticks, to try the UI and whole operations without real hardware.
    private static func debugTreatingImagesAsSticks(_ raw: [String: Any]) -> [String: Any] {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_DISK_IMAGES"] == "1" else { return raw }
        let model = raw[kDADiskDescriptionDeviceModelKey as String] as? String
        let bus = raw[kDADiskDescriptionDeviceProtocolKey as String] as? String
        guard model == "Disk Image" || bus == "Virtual Interface" else { return raw }
        var raw = raw
        raw[kDADiskDescriptionDeviceModelKey as String] = "Test Image"
        raw[kDADiskDescriptionDeviceVendorKey as String] = "TuxFlash"
        raw[kDADiskDescriptionDeviceProtocolKey as String] = "USB"
        raw[kDADiskDescriptionMediaNameKey as String] = "Test Image Media"
        raw[kDADiskDescriptionDeviceInternalKey as String] = false
        raw[kDADiskDescriptionMediaRemovableKey as String] = true
        raw[kDADiskDescriptionMediaEjectableKey as String] = true
        return raw
        #else
        return raw
        #endif
    }

    private func publish() {
        disks = Array(byName.values)
        onChange?(disks)
    }

    private static func bsdName(of disk: DADisk) -> String? {
        DADiskGetBSDName(disk).map { String(cString: $0) }
    }
}
