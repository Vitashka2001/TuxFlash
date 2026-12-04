import DiskArbitration
import Foundation
import IOKit

/// Tells physical media apart. BSD names (`disk4`) are reused as soon as a disk
/// goes away, so a stick pulled during the password prompt could be replaced by
/// another disk under the same name. The IORegistry entry ID of the IOMedia
/// object is unique for as long as the Mac runs.
enum DiskIdentity {
    /// Registry entry ID of the disk's IOMedia; 0 when unknown.
    static func mediaID(of disk: DADisk) -> UInt64 {
        let media = DADiskCopyIOMedia(disk)
        guard media != 0 else { return 0 }
        defer { IOObjectRelease(media) }
        var id: UInt64 = 0
        return IORegistryEntryGetRegistryEntryID(media, &id) == KERN_SUCCESS ? id : 0
    }

    /// Media ID of whatever is called `bsdName` right now; nil when nothing is.
    static func currentMediaID(bsdName: String) -> UInt64? {
        guard let session = DASessionCreate(kCFAllocatorDefault),
              let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, bsdName),
              DADiskCopyDescription(disk) != nil else { return nil }
        return mediaID(of: disk)
    }

    /// Throws `.diskChanged` unless `disk.bsdName` still names the confirmed medium.
    static func check(_ disk: DiskInfo) throws {
        guard disk.mediaID != 0 else { return } // unknown at selection time: nothing to compare
        guard let current = currentMediaID(bsdName: disk.bsdName), current == disk.mediaID else {
            throw OperationError.diskChanged
        }
    }
}
