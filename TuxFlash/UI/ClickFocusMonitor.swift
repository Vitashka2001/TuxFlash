import AppKit

/// Focus behaves like in regular Mac apps: a click outside a text field
/// (SHA-256, volume label) takes the focus away from it, and the app does not
/// start with the caret sitting in a field.
@MainActor
enum ClickFocusMonitor {
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            MainActor.assumeIsolated { resignIfOutside(event) }
            return event
        }
    }

    private static func resignIfOutside(_ event: NSEvent) {
        guard let window = event.window,
              window.sheetParent == nil,
              !(window is NSPanel),
              let editor = window.firstResponder as? NSText,
              let field = editor.delegate as? NSView,
              let frameView = window.contentView?.superview,
              let hit = frameView.hitTest(frameView.convert(event.locationInWindow, from: nil)),
              !hit.isDescendant(of: field)
        else { return }
        window.makeFirstResponder(nil)
    }

    /// Removes the initial focus SwiftUI gives to the first text field.
    static func clearTextFocus() {
        for window in NSApp.windows where window.isVisible && window.firstResponder is NSText {
            window.makeFirstResponder(nil)
        }
    }
}
