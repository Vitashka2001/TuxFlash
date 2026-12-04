import AppKit
import SwiftUI

/// The label column is as wide as the longest *visible* label (in the current
/// language), measured at runtime: no wasted gap between short labels and their
/// controls, and every row still lines up on one grid. Rows inside a hidden
/// Reveal do not count; the column glides to its new width. Both panes of a
/// SwitchReveal always count, so switching between them never moves the rows
/// around it (in English «SHA-256» is wider than «Device»).
private struct FormLabelWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct FormLabelWidthEnvironmentKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var formLabelWidth: CGFloat? {
        get { self[FormLabelWidthEnvironmentKey.self] }
        set { self[FormLabelWidthEnvironmentKey.self] = newValue }
    }
}

extension View {
    /// Rows of hidden content must not widen the label column.
    fileprivate func countsFormLabels(_ counts: Bool) -> some View {
        transformPreference(FormLabelWidthKey.self) { if !counts { $0 = 0 } }
    }

    /// Applied to a container of FormRows: measures their labels and gives all of
    /// them the width of the widest one. Each container is its own grid.
    func alignsFormLabels() -> some View {
        modifier(FormLabelAligner())
    }
}

private struct FormLabelAligner: ViewModifier {
    private let width = State(initialValue: CGFloat(0))

    func body(content: Content) -> some View {
        content
            .environment(\.formLabelWidth, width.wrappedValue > 0 ? width.wrappedValue : nil)
            .onPreferenceChange(FormLabelWidthKey.self) { measured in
                let new = ceil(measured)
                guard new != width.wrappedValue else { return }
                if width.wrappedValue == 0 {
                    width.wrappedValue = new
                } else {
                    // Widening is quick, so it is done before the incoming pane fades in
                    // and a long label never overlaps its control; narrowing is gentle.
                    let animation = new > width.wrappedValue ? Animation.easeOut(duration: 0.1) : LayoutAnimation.swiftUI
                    withAnimation(animation) { width.wrappedValue = new }
                }
            }
            // A nested grid (e.g. format options) keeps its labels to itself, so its
            // longer labels never push the rows above it sideways.
            .transformPreference(FormLabelWidthKey.self) { $0 = 0 }
    }
}

/// Label column + control, so all rows line up.
struct FormRow<Content: View>: View {
    let label: LocalizedStringKey
    let alignment: VerticalAlignment
    @ViewBuilder let content: Content
    @Environment(\.formLabelWidth) private var labelWidth

    /// Gap between the label column and the controls.
    static var gap: CGFloat { 14 }

    init(_ label: LocalizedStringKey, alignment: VerticalAlignment = .firstTextBaseline, @ViewBuilder content: () -> Content) {
        self.label = label
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        HStack(alignment: alignment, spacing: Self.gap) {
            Text(label)
                .fixedSize()
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: FormLabelWidthKey.self, value: proxy.size.width)
                })
                .frame(width: labelWidth, alignment: .leading)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Bold section title followed by a hairline, in the spirit of classic imaging tools.
struct SectionHeader: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.headline)
            VStack { Divider() }
        }
        .padding(.top, 4)
    }
}

// MARK: - Animated layout

/// Shared timing for everything that grows or shrinks: sections and the window itself.
enum LayoutAnimation {
    static let duration: Double = 0.25
    static let swiftUI = Animation.easeInOut(duration: duration)
}

private struct RevealHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Shows or hides content like a roller blind: the height animates between 0 and
/// the content's natural height, content is clipped (never drawn over the window)
/// and gently fades. Hidden content takes no space and gets no clicks.
struct Reveal<Content: View>: View {
    let isVisible: Bool
    @ViewBuilder let content: Content
    private let measured = State(initialValue: CGFloat(0))

    init(_ isVisible: Bool, @ViewBuilder content: () -> Content) {
        self.isVisible = isVisible
        self.content = content()
    }

    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear.preference(key: RevealHeightKey.self, value: proxy.size.height)
            })
            .onPreferenceChange(RevealHeightKey.self) { measured.wrappedValue = $0 }
            .transformPreference(RevealHeightKey.self) { $0 = 0 } // do not leak into an outer Reveal
            .countsFormLabels(isVisible)
            .frame(height: isVisible ? measured.wrappedValue : 0, alignment: .top)
            .clipped()
            .opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .animation(LayoutAnimation.swiftUI, value: isVisible)
    }
}

/// Two panes in one place (e.g. «Записати образ» ↔ «Форматувати»), switched like
/// a drawer: the height glides from one pane to the other with the content pinned
/// to the top and clipped; the old pane fades out first, then the new one fades in,
/// so the two never show through each other.
struct SwitchReveal<First: View, Second: View>: View {
    let showsFirst: Bool
    let first: First
    let second: Second
    private let firstHeight = State(initialValue: CGFloat(0))
    private let secondHeight = State(initialValue: CGFloat(0))

    init(showsFirst: Bool, @ViewBuilder first: () -> First, @ViewBuilder second: () -> Second) {
        self.showsFirst = showsFirst
        self.first = first()
        self.second = second()
    }

    var body: some View {
        ZStack(alignment: .top) {
            pane(first, visible: showsFirst, height: firstHeight)
            pane(second, visible: !showsFirst, height: secondHeight)
        }
        .frame(height: showsFirst ? firstHeight.wrappedValue : secondHeight.wrappedValue, alignment: .top)
        .clipped()
        .animation(LayoutAnimation.swiftUI, value: showsFirst)
    }

    private func pane<V: View>(_ view: V, visible: Bool, height: State<CGFloat>) -> some View {
        view
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear.preference(key: RevealHeightKey.self, value: proxy.size.height)
            })
            .onPreferenceChange(RevealHeightKey.self) { height.wrappedValue = $0 }
            .transformPreference(RevealHeightKey.self) { $0 = 0 }
            // Labels count even when hidden: the two panes are alternatives, and the
            // shared column must not change width when switching between them.
            // Disabled too, not only transparent: the hidden pane lies right under the
            // visible one, and its text fields would still show the I-beam cursor there.
            .disabled(!visible)
            .opacity(visible ? 1 : 0)
            .animation(visible ? .easeOut(duration: 0.16).delay(0.09) : .easeOut(duration: 0.1), value: visible)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }
}

/// A section whose whole header row (not just the chevron) toggles it, opening
/// like a drawer.
struct CollapsibleSection<Content: View>: View {
    let title: LocalizedStringKey
    @Binding var isExpanded: Bool
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: () -> Content) {
        self.title = title
        self._isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(LayoutAnimation.swiftUI) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 12)
                    Text(title).font(.headline)
                    VStack { Divider() }
                }
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverHighlight(padding: 2)
            .help(isExpanded ? L("Натисніть, щоб згорнути") : L("Натисніть, щоб розгорнути"))

            Reveal(isExpanded) {
                content.padding(.top, 8)
            }
        }
    }
}

/// Segmented control with a selection "thumb" that slides between the segments
/// (the system one just swaps the highlight). Whole segments are click targets;
/// unselected ones get a faint backdrop on hover.
struct SlidingSegmentedPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    var width: CGFloat = 150

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    private let hovered = State<Int?>(initialValue: nil)

    private let height: CGFloat = 24
    private let inset: CGFloat = 2

    var body: some View {
        let segment = (width - inset * 2) / CGFloat(max(options.count, 1))
        let selectedIndex = options.firstIndex { $0.value == selection } ?? 0

        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.07))

            if let hover = hovered.wrappedValue, hover != selectedIndex, isEnabled {
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .frame(width: segment, height: height - inset * 2)
                    .offset(x: inset + CGFloat(hover) * segment)
            }

            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.2) : Color.white)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.15), radius: 1.5, y: 0.5)
                .frame(width: segment, height: height - inset * 2)
                .offset(x: inset + CGFloat(selectedIndex) * segment)

            HStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    Button {
                        selection = option.value
                    } label: {
                        Text(verbatim: option.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(index == selectedIndex ? Color.primary : Color.secondary)
                            .frame(width: segment, height: height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        if inside { hovered.wrappedValue = index } else if hovered.wrappedValue == index { hovered.wrappedValue = nil }
                    }
                    .accessibilityAddTraits(index == selectedIndex ? .isSelected : [])
                }
            }
            .padding(.horizontal, inset)
        }
        .frame(width: width, height: height)
        .opacity(isEnabled ? 1 : 0.5)
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: selectedIndex)
        .animation(.easeOut(duration: 0.12), value: hovered.wrappedValue)
    }
}

struct ContentSizeKey: PreferenceKey {
    static var defaultValue = CGSize.zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        value = CGSize(width: max(value.width, next.width), height: max(value.height, next.height))
    }
}

/// Keeps the window exactly the size of its content. Height changes are animated
/// by AppKit with the top edge fixed — the window unrolls together with a drawer
/// instead of SwiftUI resizing it in jumps or content spilling past the edges.
struct WindowSizeFitter: NSViewRepresentable {
    let size: CGSize

    func makeNSView(context: Context) -> FitterView { FitterView() }

    func updateNSView(_ view: FitterView, context: Context) {
        view.fit(size)
    }

    final class FitterView: NSView {
        private var target = CGSize.zero
        private var didInitialFit = false
        private var isAnimating = false
        private var resizeObserver: NSObjectProtocol?

        deinit {
            if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
            resizeObserver = nil
            guard let window else { return }
            window.styleMask.remove(.resizable)
            // Someone else (frame restoration, SwiftUI's default size) resized the window: put it back.
            resizeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResizeNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.isAnimating else { return }
                    self.apply(animated: false)
                }
            }
            apply(animated: false)
        }

        func fit(_ size: CGSize) {
            guard size.width > 0, size.height > 0,
                  abs(size.width - target.width) > 0.5 || abs(size.height - target.height) > 0.5 else { return }
            target = size
            DispatchQueue.main.async { [weak self] in self?.apply(animated: true) }
        }

        private func apply(animated: Bool) {
            guard let window, target.width > 0, target.height > 0 else { return }
            let content = window.contentRect(forFrameRect: window.frame)
            // SwiftUI windows use a full-size content view: the title bar overlaps it.
            let titleBar = max(0, content.height - window.contentLayoutRect.height)
            let height = target.height + titleBar
            guard abs(content.height - height) > 0.5 || abs(content.width - target.width) > 0.5 else { return }
            window.styleMask.remove(.resizable)
            window.standardWindowButton(.zoomButton)?.isEnabled = false
            let resized = NSRect(x: content.minX, y: content.maxY - height, width: target.width, height: height)
            var frame = window.frameRect(forContentRect: resized)
            // Growing downwards past the Dock: slide up just enough (the top stays put otherwise).
            if let visible = window.screen?.visibleFrame, frame.minY < visible.minY {
                frame.origin.y = min(visible.minY, visible.maxY - frame.height)
            }
            if animated && didInitialFit && window.isVisible {
                animate(window, to: frame)
            } else {
                stopAnimation()
                window.setFrame(frame, display: true)
            }
            didInitialFit = true
        }

        // Stepped by hand rather than `window.animator()`: every step sets the frame
        // and lays SwiftUI out synchronously, so the content stays pinned to the top
        // edge instead of lagging behind implicit layer animations.
        private var timer: Timer?
        private var startFrame = NSRect.zero
        private var endFrame = NSRect.zero
        private var startTime: CFTimeInterval = 0

        private func animate(_ window: NSWindow, to frame: NSRect) {
            startFrame = window.frame
            endFrame = frame
            startTime = CACurrentMediaTime()
            isAnimating = true
            guard timer == nil else { return } // retargeted mid-flight: continue from here
            let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
                guard let self else { return timer.invalidate() }
                MainActor.assumeIsolated { self.step() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        private func step() {
            guard let window else { return stopAnimation() }
            let t = min(1, (CACurrentMediaTime() - startTime) / LayoutAnimation.duration)
            let e = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 // ease in-out, like SwiftUI's
            func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { (a + (b - a) * e).rounded() }
            let top = mix(startFrame.maxY, endFrame.maxY)
            let height = mix(startFrame.height, endFrame.height)
            let frame = NSRect(x: mix(startFrame.minX, endFrame.minX), y: top - height,
                               width: mix(startFrame.width, endFrame.width), height: height)
            window.setFrame(frame, display: true)
            if t >= 1 { stopAnimation() }
        }

        private func stopAnimation() {
            timer?.invalidate()
            timer = nil
            isAnimating = false
        }
    }
}

/// Icon button that copies text and briefly shows a checkmark.
struct CopyButton: View {
    let text: () -> String
    var help = L("Скопіювати")
    private let copied = State(initialValue: false)

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text(), forType: .string)
            copied.wrappedValue = true
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                copied.wrappedValue = false
            }
        } label: {
            Image(systemName: copied.wrappedValue ? "checkmark" : "doc.on.doc")
                .frame(width: 16)
        }
        .buttonStyle(.borderless)
        .hoverHighlight()
        .help(copied.wrappedValue ? L("Скопійовано") : help)
    }
}
