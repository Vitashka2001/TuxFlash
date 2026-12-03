import SwiftUI

/// «Інструкція»: what every control does and how to make a bootable stick.
/// Topics on the left, the selected topic on the right.
struct GuideView: View {
    private let topics = GuideContent.topics(english: AppLanguage.isEnglishActive)
    private let selection = State(initialValue: GuideContent.TopicID?.some(.quickStart))

    var body: some View {
        NavigationSplitView {
            List(topics, selection: selection.projectedValue) { topic in
                Label(topic.title, systemImage: topic.symbol)
                    .padding(.vertical, 2)
                    .tag(topic.id)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            if let topic = topics.first(where: { $0.id == selection.wrappedValue }) ?? topics.first {
                ScrollView {
                    TopicView(topic: topic)
                        .padding(24)
                        .frame(maxWidth: 620, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(topic.id) // start each topic at the top
            }
        }
        .frame(minWidth: 620, minHeight: 440)
    }
}

private struct TopicView: View {
    let topic: GuideContent.Topic

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(topic.title, systemImage: topic.symbol)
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
