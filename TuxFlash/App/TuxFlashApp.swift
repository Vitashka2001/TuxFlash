import SwiftUI

@main
struct TuxFlashApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var log: LogStore
    @StateObject private var state: AppState

    init() {
        // Before any text is looked up: the system language unless the user picked one.
        AppLanguage.applyAtLaunch()
        let log = LogStore()
        _log = StateObject(wrappedValue: log)
        _state = StateObject(wrappedValue: AppState(log: log))
    }

    var body: some Scene {
        Window("TuxFlash", id: WindowID.main) {
            MainView()
                .environmentObject(state)
                .environmentObject(log)
        }
        // The height is driven by WindowHeightFitter (animated, top edge fixed).
        .windowResizability(.contentMinSize)
        .commands { AppCommands(state: state, languages: LanguageSettings.shared) }

        Window("Інструкція", id: WindowID.guide) {
            GuideView()
        }
        .defaultSize(width: 640, height: 620)
    }
}

/// Menu items: the journal drawer (⌘L) and the guide in the Help menu (⌘?).
private struct AppCommands: Commands {
    @ObservedObject var state: AppState
    @ObservedObject var languages: LanguageSettings
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // TuxFlash menu → Language ▸ English / Українська / System default.
        CommandGroup(after: .appInfo) {
            Divider()
            Picker(L("Мова"), selection: Binding(get: { languages.choice }, set: { languages.choose($0) })) {
                ForEach(AppLanguage.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .disabled(state.isRunning) // the relaunch it offers cannot happen mid-write
        }
        CommandGroup(after: .toolbar) {
            Button(state.logExpanded ? L("Сховати журнал") : L("Показати журнал")) {
                withAnimation(LayoutAnimation.swiftUI) { state.logExpanded.toggle() }
            }
            .keyboardShortcut("l", modifiers: .command)
            Button(state.advancedExpanded ? L("Сховати додаткові опції") : L("Показати додаткові опції")) {
                withAnimation(LayoutAnimation.swiftUI) { state.advancedExpanded.toggle() }
            }
            .keyboardShortcut("k", modifiers: .command)
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("Інструкція TuxFlash") { openWindow(id: WindowID.guide) }
                .keyboardShortcut("?", modifiers: .command)
        }
    }
}

enum WindowID {
    static let main = "main"
    static let guide = "guide"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (`swift run`) rather than an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        ClickFocusMonitor.install()
        #if DEBUG
        // UI checks: TUXFLASH_DEBUG_APPEARANCE=light|dark
        switch ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_APPEARANCE"] {
        case "light"?: NSApp.appearance = NSAppearance(named: .aqua)
        case "dark"?: NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        // TUXFLASH_DEBUG_DUMP_MENU=1: prints the app menu (menus cannot be screenshotted without Accessibility).
        if ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_DUMP_MENU"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                func dump(_ menu: NSMenu, _ depth: Int) {
                    for item in menu.items {
                        let mark = item.state == .on ? " ✓" : ""
                        FileHandle.standardError.write(Data("\(String(repeating: "  ", count: depth))\(item.isSeparatorItem ? "—" : item.title)\(mark)\n".utf8))
                        if let submenu = item.submenu, depth < 2 { dump(submenu, depth + 1) }
                    }
                }
                if let app = NSApp.mainMenu?.items.first?.submenu { dump(app, 0) }
            }
        }
        #endif
        // SwiftUI puts the caret into the first text field; start without it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { ClickFocusMonitor.clearTextFocus() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            AppState.current?.confirmQuit() ?? true
        } ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppLanguage.spawnRelauncherIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
