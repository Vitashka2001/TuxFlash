import Foundation
import DiskArbitration

/// Refuses every mount of a disk's volumes while an operation runs, so macOS
/// does not grab the stick between unmount and the raw write.
final class MountBlocker {
    private final class Target {
        let bsdName: String
        init(bsdName: String) { self.bsdName = bsdName }
    }

    private static let approval: DADiskMountApprovalCallback = { disk, context in
        guard let context, let name = DADiskGetBSDName(disk) else { return nil }
        let target = Unmanaged<Target>.fromOpaque(context).takeUnretainedValue()
        guard MountBlocker.belongs(String(cString: name), to: target.bsdName) else { return nil }
        let dissenter = DADissenterCreate(
            kCFAllocatorDefault,
            DAReturn(truncatingIfNeeded: kDAReturnNotPermitted),
            "TuxFlash: operation in progress" as CFString
        )
        return Unmanaged.passRetained(dissenter)
    }

    private let session: DASession
    private let context: UnsafeMutableRawPointer
    private let queue = DispatchQueue(label: "TuxFlash.MountBlocker")
    private var isActive = true

    init?(bsdName: String) {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        self.session = session
        self.context = Unmanaged.passRetained(Target(bsdName: bsdName)).toOpaque()
        DARegisterDiskMountApprovalCallback(session, nil, Self.approval, context)
        DASessionSetDispatchQueue(session, queue)
    }

    /// `disk4`, `disk4s1`, `disk4s2` belong to `disk4`; `disk40` does not.
    static func belongs(_ bsdName: String, to wholeDisk: String) -> Bool {
        bsdName == wholeDisk || bsdName.hasPrefix(wholeDisk + "s")
    }

    func release() {
        guard isActive else { return }
        isActive = false
        DAUnregisterCallback(session, unsafeBitCast(Self.approval, to: UnsafeMutableRawPointer.self), context)
        DASessionSetDispatchQueue(session, nil)
        queue.sync {} // let an in-flight callback finish before freeing its context
        Unmanaged<Target>.fromOpaque(context).release()
    }

    deinit { release() }
}
