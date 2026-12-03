import Foundation

/// Pure helpers around `diskutil` and the `osascript` admin fallback (unit-tested).
enum DiskUtil {
    static let executable = "/usr/sbin/diskutil"
    static let osascript = "/usr/bin/osascript"

    static func eraseDiskArguments(
        fileSystem: FileSystem,
        label: String,
        scheme: PartitionScheme,
        device: String
    ) -> [String] {
        ["eraseDisk", fileSystem.diskutilName, label, scheme.diskutilName, device]
    }

    /// Whether a failed `diskutil` run looks like it lacked root privileges.
    static func isPermissionError(_ output: String) -> Bool {
        let text = output.lowercased()
        return [
            "-69877",                   // Couldn't open device
            "couldn't open device",
            "permission denied",
            "operation not permitted",
            "must be run as root",
            "requires root",
            "not privileged",
        ].contains { text.contains($0) }
    }

    /// osascript exits with -128 when the user dismisses the password prompt.
    static func isUserCancelled(_ output: String) -> Bool {
        output.contains("-128") || output.localizedCaseInsensitiveContains("User canceled")
    }

    /// POSIX single-quoting: safe for any byte sequence, including `'`, `$`, `` ` ``.
    static func shellQuote(_ argument: String) -> String {
        "'" + argument.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func shellCommand(_ executable: String, _ arguments: [String]) -> String {
        ([executable] + arguments).map(shellQuote).joined(separator: " ")
    }

    /// An AppleScript string literal (with the surrounding quotes).
    static func appleScriptLiteral(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    /// `do shell script "…" with administrator privileges` running exactly `arguments`.
    static func adminScript(_ executable: String, _ arguments: [String]) -> String {
        "do shell script \(appleScriptLiteral(shellCommand(executable, arguments))) with administrator privileges"
    }
}

/// Runs `diskutil`, logging every command and its output.
@MainActor
struct DiskUtilClient {
    let log: LogStore

    func unmountDisk(_ disk: DiskInfo) async throws {
        let result = try await run(["unmountDisk", disk.devicePath])
        guard !result.succeeded else { return }
        log.warning(L("Звичайне відмонтування не вдалося, пробую примусово"))
        let forced = try await run(["unmountDisk", "force", disk.devicePath])
        guard forced.succeeded else { throw OperationError.unmountFailed(forced.lastLine) }
    }

    /// `diskutil eject`; nil when the command could not even be started.
    @discardableResult
    func eject(_ disk: DiskInfo) async -> ProcessResult? {
        try? await run(["eject", disk.devicePath])
    }

    /// `diskutil eraseDisk`, first as the current user, then — only on a
    /// permission error — through the system administrator prompt.
    func eraseDisk(
        _ disk: DiskInfo,
        fileSystem: FileSystem,
        label: String,
        scheme: PartitionScheme,
        onLine: @escaping @MainActor (String) -> Void
    ) async throws {
        if let problem = VolumeLabel.validate(label, for: fileSystem) {
            throw OperationError.commandFailed(problem.message)
        }
        let arguments = DiskUtil.eraseDiskArguments(
            fileSystem: fileSystem, label: label, scheme: scheme, device: disk.devicePath
        )
        let result = try await run(arguments, onLine: onLine)
        if result.succeeded { return }
        guard DiskUtil.isPermissionError(result.output) else {
            throw OperationError.commandFailed(result.lastLine)
        }

        log.warning(L("diskutil потребує прав адміністратора — повтор через системний запит пароля"))
        log.command(L("osascript: %@ (з правами адміністратора)", DiskUtil.shellCommand(DiskUtil.executable, arguments)))
        let admin = try await ProcessRunner.run(
            DiskUtil.osascript, ["-e", DiskUtil.adminScript(DiskUtil.executable, arguments)]
        )
        logOutput(admin.output)
        if admin.succeeded { return }
        if DiskUtil.isUserCancelled(admin.output) { throw OperationError.authorizationCancelled }
        throw OperationError.commandFailed(admin.lastLine)
    }

    @discardableResult
    private func run(_ arguments: [String], onLine: (@MainActor (String) -> Void)? = nil) async throws -> ProcessResult {
        log.command("diskutil \(arguments.joined(separator: " "))")
        let log = self.log
        let result = try await ProcessRunner.run(DiskUtil.executable, arguments) { line in
            Task { @MainActor in
                log.output(line)
                onLine?(line)
            }
        }
        if !result.succeeded {
            log.error(L("diskutil завершився з кодом %@", result.status))
        }
        return result
    }

    private func logOutput(_ output: String) {
        for line in output.split(whereSeparator: \.isNewline) {
            log.output(String(line))
        }
    }
}
