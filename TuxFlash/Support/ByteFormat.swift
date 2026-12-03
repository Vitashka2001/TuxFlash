import Foundation

/// Human-readable sizes, speeds and durations in the interface language
/// (binary units): `29,8 ГБ`, `34 МБ/с`, `0:32` — or `29.8 GB`, `34 MB/s` in English.
enum ByteFormat {
    private static var units: [String] { [L("Б"), L("КБ"), L("МБ"), L("ГБ"), L("ТБ"), L("ПБ")] }

    /// `31_268_536_320` → `"29,1 ГБ"`. Values below 1 KiB are shown as whole bytes.
    static func size(_ bytes: Int64) -> String {
        guard bytes >= 1024 else { return "\(max(bytes, 0)) \(units[0])" }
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
        let unit = L("МБ/с")
        if mib < 10 { return "\(decimal(mib)) \(unit)" }
        return "\(Int(mib.rounded())) \(unit)"
    }

    /// `32` → `"0:32"`, `3723` → `"1:02:03"`.
    static func duration(seconds: Double) -> String {
        let total = Int(max(seconds, 0).rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    /// One decimal with the separator of the interface language.
    static func decimal(_ value: Double) -> String {
        let text = String(format: "%.1f", value)
        return AppLanguage.isEnglishActive ? text : text.replacingOccurrences(of: ".", with: ",")
    }
}
