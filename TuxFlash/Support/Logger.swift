import Foundation
import os

/// In-app operation log shown in the «Журнал» window, mirrored to the unified log.
@MainActor
final class LogStore: ObservableObject {
    enum Level: String {
        case info = "INFO"
        case warning = "WARN"
        case error = "ERROR"
        case command = "CMD"
    }

    struct Entry: Identifiable {
        let id = UUID()
        let date: Date
        let level: Level
        let message: String
    }

    @Published private(set) var entries: [Entry] = []

    private let osLog = os.Logger(subsystem: "app.tuxflash.TuxFlash", category: "operations")
    private let maxEntries = 5_000

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    func info(_ message: String) { append(.info, message) }
    func warning(_ message: String) { append(.warning, message) }
    func error(_ message: String) { append(.error, message) }
    func command(_ message: String) { append(.command, message) }

    func clear() { entries.removeAll() }

    func format(_ entry: Entry) -> String {
        "\(Self.timeFormatter.string(from: entry.date)) [\(entry.level.rawValue)] \(entry.message)"
    }

    var plainText: String {
        entries.map(format).joined(separator: "\n")
    }

    private func append(_ level: Level, _ message: String) {
        entries.append(Entry(date: Date(), level: level, message: message))
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        switch level {
        case .error: osLog.error("\(message, privacy: .public)")
        case .warning: osLog.warning("\(message, privacy: .public)")
        case .info, .command: osLog.info("\(message, privacy: .public)")
        }
    }
}
