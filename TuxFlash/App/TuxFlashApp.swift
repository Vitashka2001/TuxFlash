import SwiftUI

@main
struct TuxFlashApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var log: LogStore
    @StateObject private var state: AppState

    init() {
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
        .windowResizability(.contentSize)

        Window("Журнал", id: WindowID.log) {
            LogView()
                .environmentObject(log)
        }
        .defaultSize(width: 680, height: 440)
    }
}

enum WindowID {
    static let main = "main"
    static let log = "log"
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
        #endif
        // SwiftUI puts the caret into the first text field; start without it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { ClickFocusMonitor.clearTextFocus() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            AppState.current?.confirmQuit() ?? true
        } ? .terminateNow : .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
