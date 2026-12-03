import AppKit
import SwiftUI

/// Asks before the window closes (red button, Cmd+W) while `shouldClose` says no.
/// Installs a proxy `NSWindowDelegate` that forwards everything else to SwiftUI's own delegate.
struct WindowCloseGuard: NSViewRepresentable {
    let shouldClose: @MainActor () -> Bool

    func makeNSView(context: Context) -> GuardView {
        GuardView(shouldClose: shouldClose)
    }

    func updateNSView(_ view: GuardView, context: Context) {
        view.proxy.shouldClose = shouldClose
    }

    final class GuardView: NSView {
        let proxy: DelegateProxy

        init(shouldClose: @escaping @MainActor () -> Bool) {
            proxy = DelegateProxy(shouldClose: shouldClose)
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.delegate !== proxy else { return }
            proxy.original = window.delegate
            window.delegate = proxy
        }
    }

    final class DelegateProxy: NSObject, NSWindowDelegate {
        weak var original: NSWindowDelegate?
        var shouldClose: @MainActor () -> Bool

        init(shouldClose: @escaping @MainActor () -> Bool) {
            self.shouldClose = shouldClose
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            guard MainActor.assumeIsolated({ shouldClose() }) else { return false }
            return original?.windowShouldClose?(sender) ?? true
        }

        override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || (original?.responds(to: selector) ?? false)
        }

        override func forwardingTarget(for selector: Selector!) -> Any? {
            original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector)
        }
    }
}
