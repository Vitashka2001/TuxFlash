import AppKit
import Foundation

/// Looks up a UI string in Localizable.strings. Keys are the Ukrainian texts
/// themselves (the development language), so a missing translation falls back
/// to Ukrainian. Every placeholder is `%@` (or positional `%1$@` in a
/// translation); arguments of any type are inserted as their description.
/// Never build a key with string interpolation, or the lookup silently misses.
///
/// `scripts/check-strings.py` verifies that every key used in the sources has an
/// English translation with the same number of placeholders.
func L(_ key: String, _ args: Any...) -> String {
    let format = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    guard !args.isEmpty else { return format }
    return String(format: format, arguments: args.map { String(describing: $0) as NSString })
}

/// Interface language. macOS picks the localization from `AppleLanguages` in the
/// app's own defaults domain, so a change takes effect after a relaunch.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ukrainian = "uk", english = "en"

    var id: String { rawValue }

    /// Language names are always in their own language, so they can be found from either UI.
    var title: String {
        switch self {
        case .system: return L("Як у системі")
        case .ukrainian: return "Українська" // l10n-ignore: always in its own language
        case .english: return "English"
        }
    }

    private static let defaultsKey = "AppleLanguages"

    private static var domainName: String {
        Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
    }

    /// The choice stored in the app's domain (`UserDefaults.standard` would also return the system list).
    static var current: AppLanguage {
        let languages = UserDefaults.standard.persistentDomain(forName: domainName)?[defaultsKey] as? [String]
        guard let first = languages?.first else { return .system }
        return first.hasPrefix("en") ? .english : first.hasPrefix("uk") ? .ukrainian : .system
    }

    static func select(_ language: AppLanguage) {
        if language == .system {
            UserDefaults.standard.removeObject(forKey: defaultsKey)
        } else {
            UserDefaults.standard.set([language.rawValue], forKey: defaultsKey)
        }
    }

    /// Whether the interface is currently shown in English (decided at launch).
    /// Asks the strings table itself, so it always agrees with `L` — also in a bare
    /// `swift build` binary without .lproj folders (then: Ukrainian).
    static var isEnglishActive: Bool { L("uk") == "en" }

    /// Relaunching only works from an .app bundle (not from `swift run`).
    static var canRelaunch: Bool { Bundle.main.bundleIdentifier != nil }

    /// Set right before quitting to start a fresh copy once this one has exited.
    static var relaunchAfterQuit = false

    /// Called from `applicationWillTerminate`: waits for this process to exit, then opens the bundle again.
    static func spawnRelauncherIfNeeded() {
        guard relaunchAfterQuit, canRelaunch else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c",
            "while /bin/kill -0 \"$0\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$1\"",
            String(ProcessInfo.processInfo.processIdentifier),
            Bundle.main.bundlePath,
        ]
        try? process.run()
    }
}
