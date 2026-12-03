import Foundation

/// Single source of truth for the main window. All business logic lives here
/// (and in the Disks / Writer modules), not in views.
@MainActor
final class AppState: ObservableObject {
    enum Mode: Hashable {
        case writeImage
        case format
    }

    struct SelectedImage: Equatable {
        let url: URL
        let sizeBytes: Int64
        let report: ImageReport
        var fileName: String { url.lastPathComponent }
    }

    // MARK: Device
    @Published private(set) var visibleDisks: [DiskInfo] = []
    @Published var selectedDiskID: String? {
        didSet { if selectedDiskID != oldValue { result = nil } }
    }
    @Published var showLargeDisks = false {
        didSet { refreshVisibleDisks() }
    }

    // MARK: Mode & image
    @Published var mode: Mode = .writeImage {
        didSet { if mode != oldValue { result = nil } }
    }
    @Published private(set) var image: SelectedImage?
    @Published var expectedSHA256 = ""
    @Published var verifyAfterWrite = true

    // MARK: Format options
    @Published var partitionScheme: PartitionScheme = .mbr
    @Published var fileSystem: FileSystem = .fat32 {
        didSet { volumeLabel = VolumeLabel.sanitize(volumeLabel, for: fileSystem) }
    }
    @Published var volumeLabel = VolumeLabel.defaultLabel
    @Published var quickFormat = true

    // MARK: Window UI flags
    // Kept here rather than in `@State`: the Command Line Tools ship without the
    // SwiftUI macro plugin, and the project must stay buildable with `swift build`.
    @Published var showAdvancedOptions = false
    @Published var isImportingImage = false

    // MARK: Status
    struct OperationResult: Equatable {
        enum Kind { case success, failure, cancelled }
        let kind: Kind
        let message: String
    }

    @Published private(set) var isRunning = false
    @Published private(set) var progress = OperationProgress(phase: "")
    /// Outcome of the last operation, shown until the selection changes.
    @Published private(set) var result: OperationResult?

    /// For the app delegate's quit confirmation.
    static weak var current: AppState?

    let log: LogStore
    private let monitor: DiskMonitor
    private var allDisks: [DiskInfo] = []
    private var cancelToken: CancelToken?
    private var operation: Task<Void, Never>?

    init(log: LogStore) {
        self.log = log
        self.monitor = DiskMonitor(log: log)
        monitor.onChange = { [weak self] disks in
            self?.allDisks = disks
            self?.refreshVisibleDisks()
        }
        monitor.start()
        log.info("TuxFlash запущено")
        Self.current = self
    }

    var selectedDisk: DiskInfo? {
        guard let id = selectedDiskID else { return nil }
        return visibleDisks.first { $0.id == id }
    }

    /// The first reason «СТАРТ» must stay disabled, or nil when ready.
    var blockingIssue: String? {
        guard let disk = selectedDisk else { return "Оберіть пристрій" }
        if !disk.isWritable { return "Флешка захищена від запису" }
        switch mode {
        case .writeImage:
            guard let image else { return "Оберіть образ" }
            if let reason = image.report.blockingReason { return reason }
            if image.sizeBytes == 0 { return "Файл образу порожній" }
            if image.sizeBytes > disk.sizeBytes {
                return "Образ (\(ByteFormat.size(image.sizeBytes))) більший за флешку (\(ByteFormat.size(disk.sizeBytes)))"
            }
        case .format:
            if let problem = VolumeLabel.validate(volumeLabel, for: fileSystem) { return problem.message }
        }
        return nil
    }

    var canStart: Bool { !isRunning && blockingIssue == nil }

    /// Status line shown when nothing is running.
    var idleStatus: String { blockingIssue ?? "Готово до запуску" }

    // MARK: Actions

    func selectImage(at url: URL) {
        Task {
            do {
                let (size, report) = try await Task.detached(priority: .userInitiated) { () throws -> (Int64, ImageReport) in
                    let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                    guard values.isRegularFile == true, let size = values.fileSize else {
                        throw OperationError.imageRead("\(url.lastPathComponent) — не звичайний файл")
                    }
                    return (Int64(size), try ImageInspector.inspect(url: url))
                }.value
                image = SelectedImage(url: url, sizeBytes: size, report: report)
                result = nil
                log.info("Обрано образ: \(url.lastPathComponent) (\(ByteFormat.size(size))), "
                         + "тип: \(report.typeDescription), мітка: \(report.volumeLabel ?? "—")")
                if let reason = report.blockingReason { log.warning(reason) }
                if let warning = report.warning { log.warning(warning) }
            } catch {
                let message = (error as? OperationError)?.userMessage ?? error.localizedDescription
                log.error("Не вдалося відкрити образ \(url.lastPathComponent): \(message)")
                result = OperationResult(kind: .failure, message: message)
            }
        }
    }

    func setVolumeLabel(_ text: String) {
        let clean = VolumeLabel.sanitize(text, for: fileSystem)
        if clean != volumeLabel { volumeLabel = clean }
    }

    func start() {
        guard canStart else { return }
        switch mode {
        case .format:
            let kind = FormatJob.Kind.format(
                fileSystem: fileSystem, scheme: partitionScheme, label: volumeLabel, quick: quickFormat
            )
            let details = "Буде створено \(partitionScheme.title) + \(fileSystem.title), мітка «\(volumeLabel)»"
                + (quickFormat ? "." : ", а перед цим увесь диск буде затерто нулями (це довго).")
            runFormat(kind, title: "Форматування", details: details)
        case .writeImage:
            guard let image else { return }
            var details = "Образ \(image.fileName) (\(ByteFormat.size(image.sizeBytes))) буде записано побайтово."
            if let warning = image.report.warning { details += "\n\n⚠️ \(warning)." }
            runOperation(title: "Запис образу", details: details) { disk, token, report in
                let job = WriteJob(disk: disk, image: image.url, imageSize: image.sizeBytes,
                                   log: self.log, cancel: token, onProgress: report)
                return { try await job.run() }
            }
        }
    }

    /// «Відновити флешку»: wipe both edges + FAT32 / MBR / `USB` in one click.
    func restoreDrive() {
        guard !isRunning, let disk = selectedDisk, disk.isWritable else { return }
        runFormat(.restore, title: "Відновлення флешки",
                  details: "Таблиці розділів буде затерто, а флешку відформатовано у FAT32 (MBR) з міткою «USB».")
    }

    var canRestore: Bool { !isRunning && selectedDisk?.isWritable == true }

    func cancel() {
        guard isRunning, progress.isCancellable else { return }
        log.warning("Скасування на запит користувача")
        cancelToken?.cancel()
        progress.phase = "Скасування…"
        progress.isCancellable = false
    }

    /// Called on quit: stops the running operation if the user agrees.
    func confirmQuit() -> Bool {
        guard isRunning, !quitConfirmed else { return true }
        guard Dialogs.confirmQuitDuringOperation() else { return false }
        log.warning("Програму закрито під час операції")
        quitConfirmed = true
        cancelToken?.cancel()
        return true
    }

    /// Set once the user agreed to abort, so closing the window and then
    /// terminating the app does not ask twice.
    private var quitConfirmed = false

    // MARK: Operation flow

    private func runFormat(_ kind: FormatJob.Kind, title: String, details: String) {
        runOperation(title: title, details: details) { disk, token, report in
            let job = FormatJob(disk: disk, kind: kind, log: self.log, cancel: token, onProgress: report)
            return { try await job.run() }
        }
    }

    /// Shared flow: re-check → confirm → re-check → run → report (п.5.3, кроки 1–2, 11).
    private func runOperation(
        title: String,
        details: String,
        makeJob: (DiskInfo, CancelToken, @escaping @MainActor (OperationProgress) -> Void) -> () async throws -> Void
    ) {
        guard let disk = verifiedSelection() else { return }
        guard Dialogs.confirmErase(disk, details: details) else {
            log.info("\(title): скасовано в діалозі підтвердження")
            return
        }
        // The stick could have been swapped while the dialog was open.
        guard let confirmed = verifiedSelection(), confirmed.isSameDevice(as: disk) else { return }

        let token = CancelToken()
        let work = makeJob(confirmed, token) { [weak self] snapshot in
            guard let self, self.isRunning, !token.isCancelled else { return }
            self.progress = snapshot
        }
        begin(title: title, disk: confirmed, token: token)
        operation = Task { [weak self] in
            do {
                try await work()
                self?.finish(.success, "ГОТОВО — \(title.lowercased()) завершено", disk: confirmed)
            } catch {
                self?.fail(error, disk: confirmed)
            }
        }
    }

    /// Re-reads the selected disk from DiskArbitration and checks it is still the same device.
    private func verifiedSelection() -> DiskInfo? {
        guard let selected = selectedDisk else { return nil }
        guard let current = monitor.currentInfo(bsdName: selected.bsdName), current.isSameDevice(as: selected) else {
            log.error("Повторна перевірка: \(selected.bsdName) змінився або зник")
            selectedDiskID = nil
            result = OperationResult(kind: .failure, message: OperationError.diskChanged.userMessage)
            return nil
        }
        guard current.isWritable else {
            result = OperationResult(kind: .failure, message: OperationError.writeProtected.userMessage)
            return nil
        }
        return current
    }

    private var sleepAssertion: SleepAssertion?

    private func begin(title: String, disk: DiskInfo, token: CancelToken) {
        log.info("\(title): \(disk.displayName)")
        cancelToken = token
        sleepAssertion = SleepAssertion(reason: "TuxFlash: \(title.lowercased())")
        result = nil
        progress = OperationProgress(phase: "Підготовка…", fraction: nil)
        isRunning = true
    }

    private func finish(_ kind: OperationResult.Kind, _ message: String, disk: DiskInfo) {
        isRunning = false
        operation = nil
        cancelToken = nil
        sleepAssertion?.release()
        sleepAssertion = nil
        progress = OperationProgress(phase: "", fraction: kind == .success ? 1 : nil)
        result = message.isEmpty ? nil : OperationResult(kind: kind, message: message)
        guard !message.isEmpty else { return }
        switch kind {
        case .success: log.info(message)
        case .cancelled: log.warning(message)
        case .failure: log.error(message)
        }
    }

    private func fail(_ error: Error, disk: DiskInfo) {
        var opError = (error as? OperationError) ?? .commandFailed(error.localizedDescription)
        if case .io = opError, monitor.currentInfo(bsdName: disk.bsdName) == nil {
            log.error(opError.userMessage)
            opError = .diskRemoved
        }
        switch opError {
        case .authorizationCancelled:
            log.info("Авторизацію скасовано користувачем")
            finish(.cancelled, "", disk: disk) // back to the initial state, quietly
        case .cancelled:
            finish(.cancelled, opError.userMessage, disk: disk)
        default:
            finish(.failure, opError.userMessage, disk: disk)
        }
    }

    // MARK: Private

    private func refreshVisibleDisks() {
        visibleDisks = DiskFilter.visible(allDisks, showLargeDisks: showLargeDisks)
        if let id = selectedDiskID, !visibleDisks.contains(where: { $0.id == id }) {
            selectedDiskID = nil
            log.info("Обраний пристрій \(id) більше недоступний — вибір скинуто")
        }
    }
}
