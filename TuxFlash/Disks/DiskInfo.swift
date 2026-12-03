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

    var id: String { bsdName }

    /// `/dev/disk4` — buffered node, used with `diskutil`.
    var devicePath: String { "/dev/\(bsdName)" }

    /// `/dev/rdisk4` — raw node, used for imaging.
    var rawDevicePath: String { "/dev/r\(bsdName)" }

    /// Vendor + model without duplication or padding, e.g. `SanDisk Ultra`.
    var productName: String {
        let v = vendor.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (v.isEmpty, m.isEmpty) {
        case (true, true): return "Невідомий пристрій"
        case (true, false): return m
        case (false, true): return v
        case (false, false):
            return m.lowercased().hasPrefix(v.lowercased()) ? m : "\(v) \(m)"
        }
    }

    /// `SanDisk Ultra (disk4) — 29,8 ГБ`
    var displayName: String {
        var name = "\(productName) (\(bsdName)) — \(ByteFormat.size(sizeBytes))"
        if !isWritable { name += " [лише читання]" }
        return name
    }

    /// Whether `other` looks like the same physical device (guards against a
    /// different stick re-using the BSD name between selection and start).
    func isSameDevice(as other: DiskInfo) -> Bool {
        bsdName == other.bsdName
            && sizeBytes == other.sizeBytes
            && vendor == other.vendor
            && model == other.model
    }
}
