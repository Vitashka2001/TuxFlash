import SwiftUI
import AppKit

struct LogView: View {
    @EnvironmentObject private var log: LogStore

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                List(log.entries) { entry in
                    Text(log.format(entry))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(color(for: entry.level))
                        .textSelection(.enabled)
                        .id(entry.id)
                }
                .onChange(of: log.entries.count) { _ in
                    if let last = log.entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            Divider()
            HStack {
                Button("Очистити") { log.clear() }
                Spacer()
                Button("Копіювати") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(log.plainText, forType: .string)
                }
            }
            .padding(10)
        }
        .frame(minWidth: 480, minHeight: 300)
    }

    private func color(for level: LogStore.Level) -> Color {
        switch level {
        case .error: return .red
        case .warning: return .orange
        case .command: return .blue
        case .info: return .primary
        }
    }
}
