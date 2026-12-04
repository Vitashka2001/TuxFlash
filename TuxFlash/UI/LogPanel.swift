import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The «Журнал» drawer of the main window: filter, copy/save/clear and the entries.
struct LogPanel: View {
    @EnvironmentObject private var log: LogStore
    /// Height of the entry list; MainView shrinks it on short screens.
    var listHeight: CGFloat = LogPanel.preferredHeight

    static let preferredHeight: CGFloat = 170
    static let minimumHeight: CGFloat = 70

    enum Filter: String, CaseIterable, Identifiable {
        case events, all, problems

        var id: String { rawValue }

        var title: String {
            switch self {
            case .events: return L("Події")
            case .all: return L("Усе (з командами diskutil)")
            case .problems: return L("Тільки проблеми")
            }
        }

        var levels: Set<LogStore.Level> {
            switch self {
            case .events: return [.info, .success, .warning, .error]
            case .all: return Set(LogStore.Level.allCases)
            case .problems: return [.warning, .error]
            }
        }
    }

    // `State(initialValue:)` instead of the `@State` macro — see README.
    private let filterState = State(initialValue: Filter.events)
    private var filter: Filter { filterState.wrappedValue }

    private var visibleEntries: [LogStore.Entry] {
        let levels = filter.levels
        return log.entries.filter { levels.contains($0.level) }
    }

    var body: some View {
        VStack(spacing: 6) {
            toolbar
            ScrollViewReader { proxy in
                let entries = visibleEntries
                List(entries) { entry in
                    LogRow(entry: entry, time: log.time(of: entry))
                        .id(entry.id)
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
                .overlay {
                    if entries.isEmpty {
                        Text("Записів немає").foregroundStyle(.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
                .onChange(of: entries.last?.id) { last in
                    if let last { proxy.scrollTo(last, anchor: .bottom) }
                }
                .onAppear {
                    if let last = entries.last?.id { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            .frame(height: listHeight)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Picker("Фільтр", selection: filterState.projectedValue) {
                ForEach(Filter.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 230)

            let errors = log.entries.lazy.filter { $0.level == .error }.count
            if errors > 0 {
                Label(String(errors), systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .font(.caption)
                    .help(L("Помилок у журналі"))
            }

            Spacer()

            CopyButton(text: { log.plainText(levels: filter.levels) }, help: L("Скопіювати видимі записи"))

            Button(action: saveToFile) {
                Image(systemName: "square.and.arrow.down").frame(width: 16)
            }
            .buttonStyle(.borderless)
            .hoverHighlight()
            .help(L("Зберегти журнал у файл…"))

            Button { log.clear() } label: {
                Image(systemName: "trash").frame(width: 16)
            }
            .buttonStyle(.borderless)
            .hoverHighlight()
            .help(L("Очистити журнал"))
        }
    }

    private func saveToFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        let stamp = Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))
        panel.nameFieldStringValue = "tuxflash-\(stamp).log"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try log.plainText(levels: filter.levels).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            log.error(L("Не вдалося зберегти журнал: %@", error.localizedDescription))
        }
    }
}

private struct LogRow: View {
    let entry: LogStore.Entry
    let time: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(time).foregroundStyle(.secondary)
            Image(systemName: entry.level.symbol)
                .foregroundStyle(entry.level.color)
                .frame(width: 14)
            Text(entry.message)
                .foregroundStyle(entry.level == .output ? .secondary : .primary)
                .textSelection(.enabled)
        }
        .font(.system(.caption, design: .monospaced))
    }
}

extension LogStore.Level {
    var symbol: String {
        switch self {
        case .info: return "info.circle"
        case .success: return "checkmark.circle"
        case .warning: return "exclamationmark.triangle"
        case .error: return "xmark.octagon"
        case .command: return "terminal"
        case .output: return "text.alignleft"
        }
    }

    var color: Color {
        switch self {
        case .info: return .blue
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        case .command: return .purple
        case .output: return .secondary
        }
    }
}
