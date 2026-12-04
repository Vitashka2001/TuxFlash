import AppKit
import Foundation

/// Looks up a UI string in Localizable.strings. Keys are the Ukrainian texts
/// themselves (the source language), so a missing translation falls back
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

/// Interface language. By default it follows macOS: Ukrainian when it comes before
/// English in the system's preferred languages, English otherwise (English is the
/// development region, so any other language falls back to it). The user can pin one in
/// «Додаткові опції» or the app menu → Language. macOS takes the localization from
/// `AppleLanguages` in the app's own defaults domain, so the choice is written there
/// at launch, before any text is looked up, and a change takes effect after a relaunch.
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en", ukrainian = "uk", system

    var id: String { rawValue }

    /// Language names are always in their own language, so they can be found from either UI.
    var title: String {
        switch self {
        case .english: return "English"
        case .ukrainian: return "Українська" // l10n-ignore: always in its own language
        case .system: return L("Як у системі")
        }
    }

    private static let choiceKey = "interfaceLanguage"
    private static let appleLanguagesKey = "AppleLanguages"

    /// The stored choice; the system language by default.
    static var current: AppLanguage {
        guard let raw = UserDefaults.standard.string(forKey: choiceKey), let choice = AppLanguage(rawValue: raw) else {
            return .system
        }
        return choice
    }

    /// First thing at launch: makes macOS pick the localization of the stored choice.
    static func applyAtLaunch() {
        apply(current)
    }

    static func select(_ language: AppLanguage) {
        UserDefaults.standard.set(language.rawValue, forKey: choiceKey)
        apply(language)
    }

    private static func apply(_ language: AppLanguage) {
        switch language {
        case .system: UserDefaults.standard.removeObject(forKey: appleLanguagesKey)
        case .english, .ukrainian: UserDefaults.standard.set([language.rawValue], forKey: appleLanguagesKey)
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

/// The language choice shared by «Додаткові опції» and the app menu.
@MainActor
final class LanguageSettings: ObservableObject {
    static let shared = LanguageSettings()

    @Published private(set) var choice = AppLanguage.current

    /// Saves the choice and offers to relaunch, since the language changes on the next launch.
    func choose(_ language: AppLanguage) {
        guard language != choice else { return }
        choice = language
        AppLanguage.select(language)
        guard AppLanguage.canRelaunch, AppState.current?.isRunning != true,
              Dialogs.confirmRelaunchForLanguage() else { return }
        AppLanguage.relaunchAfterQuit = true
        NSApp.terminate(nil)
    }
}
