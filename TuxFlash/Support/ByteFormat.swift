import Foundation

/// Human-readable sizes, speeds and durations in Ukrainian notation
/// (binary units, decimal comma): `29,8 ГБ`, `34 МБ/с`, `0:32`.
enum ByteFormat {
    private static let units = ["Б", "КБ", "МБ", "ГБ", "ТБ", "ПБ"]

    /// `31_268_536_320` → `"29,1 ГБ"`. Values below 1 KiB are shown as whole bytes.
    static func size(_ bytes: Int64) -> String {
        guard bytes >= 1024 else { return "\(max(bytes, 0)) Б" }
        var value = Double(bytes)
        var unit = 0
        while value >= 1024, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        return "\(decimal(value)) \(units[unit])"
    }

    /// Transfer speed in МБ/с (MiB/s): one decimal below 10, whole numbers above.
    static func speed(bytesPerSecond: Double) -> String {
        let mib = max(bytesPerSecond, 0) / (1024 * 1024)
        if mib < 10 { return "\(decimal(mib)) МБ/с" }
        return "\(Int(mib.rounded())) МБ/с"
    }

    /// `32` → `"0:32"`, `3723` → `"1:02:03"`.
    static func duration(seconds: Double) -> String {
        let total = Int(max(seconds, 0).rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    private static func decimal(_ value: Double) -> String {
        String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }
}
