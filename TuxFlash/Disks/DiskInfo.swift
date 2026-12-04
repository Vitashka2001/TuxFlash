import Foundation

/// A whole, physical, external disk that is safe to offer as a write target.
struct DiskInfo: Identifiable, Hashable {
    /// BSD name of the whole disk, e.g. `disk4`.
    let bsdName: String
    let vendor: String
    let model: String
    let sizeBytes: Int64
    let isWritable: Bool
    let isRemovable: Bool
    /// Bus protocol as reported by DiskArbitration, e.g. `USB`, `Secure Digital`.
    let busProtocol: String
    /// IORegistry ID of the medium (see `DiskIdentity`); 0 when unknown.
    var mediaID: UInt64 = 0

    var id: String { bsdName }

    /// `/dev/disk4` — buffered node, used with `diskutil`.
    var devicePath: String { "/dev/\(bsdName)" }

    /// `/dev/rdisk4` — raw node, used for imaging.
    var rawDevicePath: String { "/dev/r\(bsdName)" }

    /// Placeholder vendor strings some USB bridges report instead of a brand.
    static let genericVendors: Set<String> = ["usb", "generic", "mass", "mass storage", "storage", "unknown", "multiple", "usb2.0", "usb3.0"]

    /// Vendor + model without duplication, padding or placeholder vendors, e.g. `SanDisk Ultra`.
    var productName: String {
        var v = vendor.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if Self.genericVendors.contains(v.lowercased()) { v = "" }
        switch (v.isEmpty, m.isEmpty) {
        case (true, true): return L("Невідомий пристрій")
        case (true, false): return m
        case (false, true): return v
        case (false, false):
            return m.lowercased().contains(v.lowercased()) ? m : "\(v) \(m)"
        }
    }

    /// `SanDisk Ultra (disk4) — 29,8 ГБ`
    var displayName: String {
        var name = "\(productName) (\(bsdName)) — \(ByteFormat.size(sizeBytes))"
        if !isWritable { name += L(" [лише читання]") }
        return name
    }

    /// Whether `other` is the same physical medium (guards against a different
    /// stick re-using the BSD name between selection and start — even an
    /// identical one, thanks to the registry ID).
    func isSameDevice(as other: DiskInfo) -> Bool {
        bsdName == other.bsdName
            && sizeBytes == other.sizeBytes
            && vendor == other.vendor
            && model == other.model
            && (mediaID == 0 || other.mediaID == 0 || mediaID == other.mediaID)
    }
}
