import AppKit
import SwiftUI

enum FormRowLayout {
    static let labelWidth: CGFloat = 126
}

/// Fixed-width label column + control, so all rows line up.
struct FormRow<Content: View>: View {
    let label: LocalizedStringKey
    let alignment: VerticalAlignment
    @ViewBuilder let content: Content

    init(_ label: LocalizedStringKey, alignment: VerticalAlignment = .firstTextBaseline, @ViewBuilder content: () -> Content) {
        self.label = label
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        HStack(alignment: alignment, spacing: 8) {
            Text(label)
                .frame(width: FormRowLayout.labelWidth, alignment: .leading)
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
            .frame(height: isVisible ? measured.wrappedValue : 0, alignment: .top)
            .clipped()
            .opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .animation(LayoutAnimation.swiftUI, value: isVisible)
    }
}

/// A section whose whole header row (not just the chevron) toggles it, opening
/// like a drawer. When collapsed, `summary` tells what is inside.
struct CollapsibleSection<Content: View>: View {
    let title: LocalizedStringKey
    let summary: String?
    @Binding var isExpanded: Bool
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, isExpanded: Binding<Bool>, summary: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.summary = summary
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
                    Text(summary ?? "")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .opacity(isExpanded ? 0 : 1)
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
