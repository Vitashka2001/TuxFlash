import Foundation

struct ProcessResult {
    let status: Int32
    /// stdout and stderr, interleaved.
    let output: String

    var succeeded: Bool { status == 0 }

    /// Last non-empty output line — usually the most useful error text.
    var lastLine: String {
        output.split(whereSeparator: \.isNewline).last.map(String.init) ?? L("код виходу %@", status)
    }
}

/// Runs a command without a shell (arguments are passed verbatim).
enum ProcessRunner {
    static func run(
        _ executable: String,
        _ arguments: [String],
        onLine: (@Sendable (String) -> Void)? = nil
    ) async throws -> ProcessResult {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardInput = FileHandle.nullDevice
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()

            let reader = pipe.fileHandleForReading
            var output = Data()
            var pending = Data()
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { break }
                output.append(chunk)
                guard let onLine else { continue }
                pending.append(chunk)
                while let newline = pending.firstIndex(of: 0x0A) {
                    let line = String(decoding: pending[pending.startIndex..<newline], as: UTF8.self)
                    pending.removeSubrange(pending.startIndex...newline)
                    if !line.isEmpty { onLine(line) }
                }
            }
            if let onLine, !pending.isEmpty { onLine(String(decoding: pending, as: UTF8.self)) }
            process.waitUntilExit()
            return ProcessResult(status: process.terminationStatus, output: String(decoding: output, as: UTF8.self))
        }.value
    }
}
