import AppKit
import SwiftUI

/// «Інструкція»: what every control does and how to make a bootable stick.
///
/// Own sidebar instead of NavigationSplitView: the system split view only slides
/// the detail column and then redraws it at the new width in one jump. Here the
/// sidebar is a fixed-width column that moves in from the leading edge while
/// SwiftUI animates the detail's width frame by frame.
struct GuideView: View {
    private let topics = GuideContent.topics(english: AppLanguage.isEnglishActive)
    private let selection = State(initialValue: GuideContent.TopicID?.some(.quickStart))
    private let sidebarVisible = State(initialValue: UserDefaults.standard.object(forKey: "guideSidebarVisible") as? Bool ?? true)

    static let sidebarWidth: CGFloat = 220
    static let sidebarAnimation = Animation.spring(response: 0.28, dampingFraction: 1)

    private var topic: GuideContent.Topic? {
        topics.first { $0.id == selection.wrappedValue } ?? topics.first
    }

    var body: some View {
        HStack(spacing: 0) {
            if sidebarVisible.wrappedValue {
                // The separator is an overlay on the sidebar's edge: it moves with it as one layer.
                sidebar
                    .frame(width: Self.sidebarWidth)
                    .background(SidebarMaterial())
                    .overlay(alignment: .trailing) {
                        Rectangle()
                            .fill(Color(nsColor: .separatorColor))
                            .frame(width: 1)
                    }
                    .zIndex(1)
                    .transition(.move(edge: .leading))
            }
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipped()
        .frame(minWidth: 560, minHeight: 440)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: toggleSidebar) {
                    Label("Бічна панель", systemImage: "sidebar.left")
                }
                .help(sidebarVisible.wrappedValue ? L("Сховати бічну панель (⌃⌘S)") : L("Показати бічну панель (⌃⌘S)"))
                .keyboardShortcut("s", modifiers: [.control, .command])
            }
        }
        #if DEBUG
        .task {
            // TUXFLASH_DEBUG_DEMO=1: the sidebar toggles every 2 s, for frame captures.
            guard ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_DEMO"] == "1" else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                toggleSidebar()
            }
        }
        #endif
    }

    private var sidebar: some View {
        List(selection: selection.projectedValue) {
            ForEach(topics) { topic in
                Label(topic.title, systemImage: topic.symbol)
                    .lineLimit(1)
                    .padding(.vertical, 2)
                    .tag(topic.id)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private var detail: some View {
        if let topic {
            ScrollView {
                TopicView(topic: topic)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 24)
                    .frame(maxWidth: 680, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(topic.id) // every topic starts at the top
        }
    }

    private func toggleSidebar() {
        withAnimation(Self.sidebarAnimation) { sidebarVisible.wrappedValue.toggle() }
        UserDefaults.standard.set(sidebarVisible.wrappedValue, forKey: "guideSidebarVisible")
    }
}

/// Translucent sidebar background, as in system apps.
private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct TopicView: View {
    let topic: GuideContent.Topic

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: topic.symbol)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 26, alignment: .leading)
                Text(topic.title)
            }
            .font(.title2.weight(.semibold))
            .padding(.bottom, 2)
            ForEach(Array(topic.blocks.enumerated()), id: \.offset) { _, block in
                BlockView(block: block)
            }
        }
        .textSelection(.enabled)
    }
}

private struct BlockView: View {
    let block: GuideContent.Block

    var body: some View {
        switch block {
        case .heading(let text):
            Text(text).font(.headline).padding(.top, 6)
        case .text(let text):
            Text(markdown(text)).fixedSize(horizontal: false, vertical: true)
        case .steps(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: "\(index + 1).")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 18, alignment: .trailing)
                        Text(markdown(item)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .bullets(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.secondary).frame(width: 18, alignment: .trailing)
                        Text(markdown(item)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .terms(let items):
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(markdown(item.term)).fontWeight(.semibold)
                        Text(markdown(item.meaning))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .note(let kind, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: kind.symbol).foregroundStyle(kind.color)
                Text(markdown(text)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(kind.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(kind.color.opacity(0.25)))
        case .code(let text):
            Text(text)
                .font(.system(.callout, design: .monospaced))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

private extension GuideContent.NoteKind {
    var symbol: String {
        switch self {
        case .tip: return "lightbulb"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .tip: return .accentColor
        case .warning: return .orange
        }
    }
}
