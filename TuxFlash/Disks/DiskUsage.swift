import Foundation

/// One partition (or a file system written straight onto the whole disk), as
/// DiskArbitration describes it.
struct PartitionInfo: Equatable {
    /// `disk4s1`, or `disk4` for a file system without a partition table.
    let bsdName: String
    let sizeBytes: Int64
    let volumeName: String?
    /// `msdos`, `exfat`, `hfs`, `apfs`, `cd9660`, … — known even when not mounted.
    let volumeKind: String?
    /// `MS-DOS (FAT32)`, `ExFAT`, … — reported by newer macOS versions.
    let volumeType: String?
    /// Partition type: a GPT GUID or an MBR name such as `Linux`, `DOS_FAT_32`.
    let content: String?
    /// The partition's own name: a GPT label such as `ISO9660` (written by Linux image tools).
    var mediaName: String? = nil
    let mountPath: URL?

    /// Partition number for ordering (`disk4s2` → 2; the whole disk → 0).
    var number: Int {
        guard bsdName.count > 4, let range = bsdName.range(of: "s", options: .backwards, range: bsdName.index(bsdName.startIndex, offsetBy: 4)..<bsdName.endIndex) else {
            return 0
        }
        return Int(bsdName[range.upperBound...]) ?? 0
    }

    /// `FAT32`, `exFAT`, `ISO 9660`, `Linux`, `EFI`…
    var formatName: String {
        if let type = volumeType {
            switch type {
            case "MS-DOS (FAT32)": return "FAT32"
            case "MS-DOS (FAT16)": return "FAT16"
            case "MS-DOS (FAT12)": return "FAT12"
            case "ExFAT": return "exFAT"
            default: if !type.isEmpty { return type }
            }
        }
        switch volumeKind {
        case "msdos": return "FAT"
        case "exfat": return "exFAT"
        case "hfs": return "Mac OS Extended"
        case "apfs": return "APFS"
        case "ntfs": return "NTFS"
        case "cd9660": return "ISO 9660"
        case "udf": return "UDF"
        case let kind? where !kind.isEmpty: return kind
        default: break
        }
        if isEFI { return "EFI" }
        // Hybrid ISOs: the image partition carries no file system macOS can read, but its GPT name says what it is.
        if let name = mediaName?.uppercased().replacingOccurrences(of: " ", with: ""), name.contains("ISO9660") {
            return "ISO 9660"
        }
        switch content?.uppercased() {
        case "LINUX", "0FC63DAF-8483-4772-8E79-3D69D8477DE4": return "Linux"
        case "LINUX_SWAP", "0657FD6D-A4AB-43C4-84E5-0933C84B4F4F": return L("Linux (підкачка)")
        case "APPLE_APFS", "7C3457EF-0000-11AA-AA11-00306543ECAC": return "APFS"
        case "APPLE_HFS", "48465300-0000-11AA-AA11-00306543ECAC": return "Mac OS Extended"
        default: return L("невідомий формат")
        }
    }

    var isEFI: Bool {
        switch content?.uppercased() {
        case "EFI", "C12A7328-F81F-11D2-BA4B-00A0C93EC93B": return true
        default: return false
        }
    }
}

/// Free and total space of a mounted file system.
struct VolumeSpace: Equatable {
    let total: Int64
    let available: Int64

    /// Reads the numbers Finder shows; nil when the volume is gone.
    static func of(_ mountPath: URL) -> VolumeSpace? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]
        guard let values = try? mountPath.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacity else { return nil }
        return VolumeSpace(total: Int64(total), available: Int64(available))
    }
}

/// What the stick holds, for the bar under the device list (pure, unit-tested).
struct DiskUsage: Equatable {
    struct Segment: Equatable, Identifiable {
        enum Kind: Equatable {
            /// A mounted volume: the part of `size` that is in use, the rest is free.
            case mounted(used: Int64, free: Int64)
            /// A partition macOS has not mounted (Linux, an ISO image, EFI…).
            case unmounted
        }
        let id: String
        let kind: Kind
        /// Share of the disk this partition takes.
        let size: Int64
        /// `«USB» · FAT32 · 61,5 ГБ · змонтовано`, for the tooltip.
        let title: String
        /// `USB · FAT32` — volume name and format, for the legend.
        let shortTitle: String
    }

    let diskSize: Int64
    let segments: [Segment]

    var used: Int64 { segments.reduce(0) { if case .mounted(let used, _) = $1.kind { return $0 + used }; return $0 } }
    var free: Int64 { segments.reduce(0) { if case .mounted(_, let free) = $1.kind { return $0 + free }; return $0 } }
    var unmounted: Int64 { segments.reduce(0) { $1.kind == .unmounted ? $0 + $1.size : $0 } }
    var unallocated: Int64 { max(0, diskSize - segments.reduce(0) { $0 + $1.size }) }
    var hasMountedVolume: Bool { segments.contains { if case .mounted = $0.kind { return true }; return false } }

    /// Smaller than this share of the disk is not worth a legend entry (EFI partitions,
    /// alignment gaps, the GPT backup at the end).
    static let negligibleShare = 0.01

    /// The partition that defines the stick: the biggest one.
    var mainSegment: Segment? { segments.max { $0.size < $1.size } }

    func isNegligible(_ bytes: Int64) -> Bool { Double(bytes) < Double(diskSize) * Self.negligibleShare }

    /// Partitions in disk order; `space(path)` gives the free space of a mounted one.
    static func make(diskSize: Int64, partitions: [PartitionInfo], space: (URL) -> VolumeSpace?) -> DiskUsage {
        var remaining = max(diskSize, 0)
        var segments: [Segment] = []
        // A hybrid ISO's EFI partition lies inside the ISO partition; never count past the disk's end.
        for partition in partitions.sorted(by: { $0.number < $1.number }) where remaining > 0 {
            let size = min(max(partition.sizeBytes, 0), remaining)
            guard size > 0 else { continue }
            remaining -= size
            var title = partition.formatName + " · " + ByteFormat.size(size)
            var shortTitle = partition.formatName
            if let name = partition.volumeName?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
                title = "«\(name)» · " + title
                shortTitle = name + " · " + shortTitle
            }
            let kind: Segment.Kind
            if let path = partition.mountPath, let volume = space(path) {
                let free = min(max(volume.available, 0), size)
                kind = .mounted(used: max(0, min(volume.total, size) - free), free: free)
                title += " · " + L("змонтовано")
            } else {
                kind = .unmounted
                title += " · " + L("не змонтовано")
            }
            segments.append(Segment(id: partition.bsdName, kind: kind, size: size, title: title, shortTitle: shortTitle))
        }
        return DiskUsage(diskSize: max(diskSize, 0), segments: segments)
    }
}
