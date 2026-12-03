import Foundation

enum PartitionScheme: String, CaseIterable, Identifiable {
    case mbr, gpt

    var id: String { rawValue }
    var title: String { self == .mbr ? "MBR" : "GPT" }
    /// Argument for `diskutil eraseDisk`.
    var diskutilName: String { self == .mbr ? "MBRFormat" : "GPT" }
}

enum FileSystem: String, CaseIterable, Identifiable {
    case fat32, exfat

    var id: String { rawValue }
    var title: String { self == .fat32 ? "FAT32" : "exFAT" }
    /// Argument for `diskutil eraseDisk`.
    var diskutilName: String { self == .fat32 ? "FAT32" : "ExFAT" }
    var maxLabelLength: Int { self == .fat32 ? 11 : 15 }
}

/// Volume label rules. `sanitize` is applied while typing; `validate` before start.
enum VolumeLabel {
    static let defaultLabel = "USB"

    /// Characters FAT forbids in a volume label (besides lowercase and non-ASCII).
    private static let fat32Forbidden = Set("\"*+,./:;<=>?[\\]|")
    /// Characters exFAT forbids in a volume label.
    private static let exfatForbidden = Set("\"*/:<>?\\|")

    enum Problem: Equatable {
        case empty
        case tooLong(max: Int)
        case invalidCharacter(Character)
        case leadingSpace

        var message: String {
            switch self {
            case .empty: return L("Мітка тому не може бути порожньою")
            case .tooLong(let max): return L("Мітка тому — не більше %@ символів", max)
            case .invalidCharacter(let c): return L("Недопустимий символ у мітці: «%@»", c)
            case .leadingSpace: return L("Мітка тому не може починатися з пробілу")
            }
        }
    }

    /// Makes a label acceptable for `fs`: FAT32 → UPPERCASE ASCII; drops
    /// forbidden characters and truncates to the length limit.
    static func sanitize(_ input: String, for fs: FileSystem) -> String {
        let base = fs == .fat32 ? input.uppercased() : input
        var result = ""
        for character in base where isAllowed(character, for: fs) {
            guard length(of: result + String(character), for: fs) <= fs.maxLabelLength else { break }
            result.append(character)
        }
        return result
    }

    static func validate(_ label: String, for fs: FileSystem) -> Problem? {
        if label.isEmpty { return .empty }
        if label.hasPrefix(" ") { return .leadingSpace }
        if let bad = label.first(where: { !isAllowed($0, for: fs) || (fs == .fat32 && $0.isLowercase) }) {
            return .invalidCharacter(bad)
        }
        if length(of: label, for: fs) > fs.maxLabelLength { return .tooLong(max: fs.maxLabelLength) }
        return nil
    }

    private static func isAllowed(_ c: Character, for fs: FileSystem) -> Bool {
        guard let scalar = c.unicodeScalars.first, c.unicodeScalars.count == 1 else { return false }
        if scalar.properties.generalCategory == .control { return false }
        switch fs {
        case .fat32:
            return scalar.isASCII && scalar.value >= 0x20 && !fat32Forbidden.contains(c)
        case .exfat:
            return !exfatForbidden.contains(c)
        }
    }

    /// FAT32 labels are single-byte; exFAT stores UTF-16 code units.
    private static func length(of label: String, for fs: FileSystem) -> Int {
        fs == .fat32 ? label.utf8.count : label.utf16.count
    }
}
