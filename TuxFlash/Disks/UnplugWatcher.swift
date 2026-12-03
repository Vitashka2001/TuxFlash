import Foundation
import IOKit

/// Notices when the USB device behind a disk is physically unplugged. After
/// `diskutil eject` the disk itself is already gone from DiskArbitration, but the
/// USB device stays attached until the stick is pulled out — so this is the only
/// way to know that «її можна виймати» has actually happened.
final class UnplugWatcher {
    private let onUnplug: @MainActor () -> Void
    private var port: IONotificationPortRef?
    private var device: io_object_t = 0
    private var notification: io_object_t = 0

    /// `kIOMessageServiceIsTerminated` (a C macro, not imported into Swift).
    private static let serviceTerminated: UInt32 = 0xE000_0010

    /// nil when there is no USB device above the disk (e.g. a built-in SD reader)
    /// or the notification could not be set up.
    init?(bsdName: String, onUnplug: @escaping @MainActor () -> Void) {
        self.onUnplug = onUnplug
        guard let device = Self.usbDevice(of: bsdName) else { return nil }
        self.device = device
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return nil }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = IOServiceAddInterestNotification(port, device, kIOGeneralInterest, { context, _, message, _ in
            guard message == UnplugWatcher.serviceTerminated, let context else { return }
            let watcher = Unmanaged<UnplugWatcher>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.onUnplug() }
        }, context, &notification)
        guard status == KERN_SUCCESS else { return nil }
    }

    deinit {
        if notification != 0 { IOObjectRelease(notification) }
        if let port { IONotificationPortDestroy(port) }
        if device != 0 { IOObjectRelease(device) }
    }

    /// Walks up the IOService plane from the disk to the USB device it lives on.
    private static func usbDevice(of bsdName: String) -> io_object_t? {
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else { return nil }
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        while entry != 0 {
            if IOObjectConformsTo(entry, "IOUSBHostDevice") != 0 || IOObjectConformsTo(entry, "IOUSBDevice") != 0 {
                return entry // retained: released in deinit
            }
            var parent: io_registry_entry_t = 0
            let status = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
            IOObjectRelease(entry)
            entry = status == KERN_SUCCESS ? parent : 0
        }
        return nil
    }
}
