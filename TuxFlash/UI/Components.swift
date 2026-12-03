import AppKit
import SwiftUI

enum FormRowLayout {
    static let labelWidth: CGFloat = 126
}

/// Fixed-width label column + control, so all rows line up.
struct FormRow<Content: View>: View {
    let label: String
    let alignment: VerticalAlignment
    @ViewBuilder let content: Content

    init(_ label: String, alignment: VerticalAlignment = .firstTextBaseline, @ViewBuilder content: () -> Content) {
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
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.headline)
            VStack { Divider() }
        }
        .padding(.top, 4)
    }
}

/// A section whose whole header row (not just the triangle) toggles it.
/// The state survives relaunches; when collapsed, `summary` tells what is inside.
struct CollapsibleSection<Content: View>: View {
    let title: String
    let summary: String?
    private let storageKey: String
    private let expanded: State<Bool>
    @ViewBuilder let content: Content

    init(_ title: String, storageKey: String, defaultExpanded: Bool = false, summary: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.summary = summary
        self.storageKey = storageKey
        self.expanded = State(initialValue: UserDefaults.standard.object(forKey: storageKey) as? Bool ?? defaultExpanded)
        self.content = content()
    }

    private var isExpanded: Bool { expanded.wrappedValue }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: toggle) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 12)
                    Text(title).font(.headline)
                    if !isExpanded, let summary {
                        Text(summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    VStack { Divider() }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverHighlight(padding: 2)
            .help(isExpanded ? "Натисніть, щоб згорнути" : "Натисніть, щоб розгорнути")
            .padding(.top, 2)

            if isExpanded {
                content
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func toggle() {
        withAnimation(.easeOut(duration: 0.2)) { expanded.wrappedValue.toggle() }
        UserDefaults.standard.set(expanded.wrappedValue, forKey: storageKey)
    }
}

/// Icon button that copies text and briefly shows a checkmark.
struct CopyButton: View {
    let text: () -> String
    var help = "Скопіювати"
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
        .help(copied.wrappedValue ? "Скопійовано" : help)
    }
}
