import SwiftUI

// Hover feedback: only a soft shadow, never a size change — scaling makes buttons
// "jump" and menus tremble. `State(initialValue:)` instead of the `@State` macro:
// the Command Line Tools ship without the SwiftUI macro plugin (see README).

/// Bordered button: a soft shadow on hover. In dark mode a black shadow is almost
/// invisible, so it is denser and the button also brightens slightly.
/// Debug builds: `TUXFLASH_DEBUG_FORCE_HOVER=1` shows every hover effect at once (for screenshots).
private enum HoverDebug {
    #if DEBUG
    static let forced = ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_FORCE_HOVER"] == "1"
    #else
    static let forced = false
    #endif
}

private struct HoverShadowModifier: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    private let hovering = State(initialValue: false)

    func body(content: Content) -> some View {
        let active = (hovering.wrappedValue || HoverDebug.forced) && isEnabled
        let dark = colorScheme == .dark
        content
            .brightness(active && dark ? 0.12 : 0)
            .shadow(
                color: .black.opacity(active ? (dark ? 0.6 : 0.18) : 0),
                radius: active ? (dark ? 6 : 4) : 0,
                x: 0,
                y: active ? 2 : 0
            )
            .animation(.easeOut(duration: 0.15), value: active)
            .onHover { hovering.wrappedValue = $0 }
    }
}

/// Borderless button / clickable row: a faint backdrop with a shadow on hover.
/// Put it on every element separately, not on a Group — otherwise they share hover state.
private struct HoverBackdropModifier: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    private let hovering = State(initialValue: false)
    let cornerRadius: CGFloat
    let padding: CGFloat

    func body(content: Content) -> some View {
        let active = (hovering.wrappedValue || HoverDebug.forced) && isEnabled
        let dark = colorScheme == .dark
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(active ? (dark ? 0.12 : 0.05) : 0))
                    .shadow(color: .black.opacity(active ? (dark ? 0.5 : 0.15) : 0), radius: active ? 3 : 0, y: active ? 1 : 0)
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .animation(.easeOut(duration: 0.15), value: active)
            .onHover { hovering.wrappedValue = $0 }
    }
}

extension View {
    /// Soft shadow on hover — for bordered buttons.
    func hoverLift() -> some View { modifier(HoverShadowModifier()) }

    /// Faint backdrop on hover — for icon buttons and clickable rows.
    func hoverHighlight(cornerRadius: CGFloat = 5, padding: CGFloat = 3) -> some View {
        modifier(HoverBackdropModifier(cornerRadius: cornerRadius, padding: padding))
    }
}
