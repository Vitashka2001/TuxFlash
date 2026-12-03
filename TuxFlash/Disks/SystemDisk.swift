import Foundation
import IOKit

/// Finds the whole disks that back the running system, so they can never be
/// offered as a target — including when macOS is booted from an external drive.
enum SystemDisk {
    /// Mount points whose backing disks must be protected.
    private static let protectedMountPoints = ["/", "/System/Volumes/Data"]

    /// BSD names of every whole disk (synthesized APFS container *and* the
    /// physical store under it) that backs the system volumes.
    static func protectedWholeDisks() -> Set<String> {
        var result = Set<String>()
        for mountPoint in protectedMountPoints {
            guard let device = mountedDeviceBSDName(for: mountPoint) else { continue }
            result.formUnion(wholeDisksBacking(bsdName: device))
            if let whole = wholeDiskName(of: device) { result.insert(whole) }
        }
        return result
    }

    /// `/dev/disk3s1s1` for `/` → `disk3s1s1`.
    static func mountedDeviceBSDName(for path: String) -> String? {
        var fs = statfs()
        guard statfs(path, &fs) == 0 else { return nil }
        let from = withUnsafePointer(to: &fs.f_mntfromname) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
        guard from.hasPrefix("/dev/") else { return nil }
        return String(from.dropFirst("/dev/".count))
    }

    /// `disk3s1s1` → `disk3`; `disk4` → `disk4`; anything else → nil.
    static func wholeDiskName(of bsdName: String) -> String? {
        guard bsdName.hasPrefix("disk") else { return nil }
        let digits = bsdName.dropFirst(4).prefix { $0.isNumber }
        guard !digits.isEmpty else { return nil }
        return "disk\(digits)"
    }

    /// Walks up the IOService plane from `bsdName` and collects every whole
    /// `IOMedia` on the way (e.g. `disk3` and the physical store `disk0`).
    static func wholeDisksBacking(bsdName: String) -> Set<String> {
        var result = Set<String>()
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else { return result }
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, matching)

        while entry != 0 {
            if IOObjectConformsTo(entry, "IOMedia") != 0,
               property(entry, "Whole") as? Bool == true,
               let name = property(entry, "BSD Name") as? String {
                result.insert(name)
            }
            var parent: io_registry_entry_t = 0
            let kr = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
            IOObjectRelease(entry)
            entry = (kr == KERN_SUCCESS) ? parent : 0
        }
        return result
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue()
    }
}
