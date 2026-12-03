import Foundation
import UniformTypeIdentifiers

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
        didSet { if selectedDiskID != oldValue && !isAdjustingSelection { result = nil } }
    }
    /// Programmatic selection changes (stick pulled, auto-select) keep the last result visible.
    private var isAdjustingSelection = false
    @Published var showLargeDisks = false {
        didSet { refreshVisibleDisks() }
    }

    // MARK: Mode & image
    @Published var mode: Mode = .writeImage {
        didSet { if mode != oldValue { result = nil } }
    }
    @Published private(set) var image: SelectedImage?
    @Published var expectedSHA256 = ""
    /// SHA-256 of the selected image, once computed («Порахувати» or during writing).
    @Published private(set) var computedSHA256: String?
    @Published var verifyAfterWrite = true

    // MARK: Format options
    @Published var partitionScheme: PartitionScheme = .mbr
    @Published var fileSystem: FileSystem = .fat32 {
        didSet { volumeLabel = VolumeLabel.sanitize(volumeLabel, for: fileSystem) }
    }
    @Published var volumeLabel = VolumeLabel.defaultLabel
    @Published var quickFormat = true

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
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        log.info("TuxFlash \(version) запущено, macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        Self.current = self
        #if DEBUG
        // UI checks without clicking: TUXFLASH_DEBUG_MODE=format
        if ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_MODE"] == "format" { mode = .format }
        #endif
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
            if checksumStatus == .invalid { return "SHA-256 має містити 64 шістнадцяткові символи" }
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

    /// Pasted checksum vs. the computed one (п.5.2).
    var checksumStatus: ChecksumStatus {
        ChecksumStatus(expected: expectedSHA256, computed: computedSHA256)
    }

    var canComputeChecksum: Bool { !isRunning && image != nil }

    /// Status line shown when nothing is running.
    var idleStatus: String { blockingIssue ?? "Готово до запуску" }

    // MARK: Actions

    nonisolated static let imageExtensions: Set<String> = ["iso", "img"]

    nonisolated static func isSupportedImage(_ url: URL) -> Bool {
        imageExtensions.contains(url.pathExtension.lowercased())
    }

    /// Drag & drop of an image file onto the window (switches to «Записати образ»).
    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !isRunning, let provider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }) else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, _ in
            let url: URL? = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
            Task { @MainActor [weak self] in
                guard let self, let url, !self.isRunning else { return }
                guard Self.isSupportedImage(url) else {
                    self.log.warning("Перетягнуто непідтримуваний файл: \(url.lastPathComponent)")
                    self.result = OperationResult(kind: .failure, message: "Підтримуються лише образи .iso та .img")
                    return
                }
                self.mode = .writeImage
                self.selectImage(at: url)
            }
        }
        return true
    }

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
                computedSHA256 = nil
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

    /// Eject button next to the device list.
    func ejectSelectedDisk() {
        guard !isRunning, let disk = selectedDisk else { return }
        Task {
            log.info("Вилучення \(disk.displayName)")
            await DiskUtilClient(log: log).eject(disk)
            if monitor.currentInfo(bsdName: disk.bsdName) == nil {
                result = OperationResult(kind: .success, message: "Флешку вилучено — її можна виймати")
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
            if checksumStatus == .mismatch {
                guard Dialogs.confirmChecksumMismatch() else { return }
                log.warning("Запис попри розбіжність SHA-256 (підтверджено користувачем)")
            }
            let expected = Hashing.normalizeSHA256(expectedSHA256)
            let verify = verifyAfterWrite
            runOperation(title: "Запис образу", details: details) { disk, token, report in
                let job = WriteJob(disk: disk, image: image.url, imageSize: image.sizeBytes, verify: verify,
                                   log: self.log, cancel: token, onProgress: report)
                return { [weak self] in
                    try await job.run()
                    guard let hash = job.imageSHA256 else { return nil }
                    if self?.image?.url == image.url { self?.computedSHA256 = hash }
                    if let expected, expected != hash {
                        return OperationResult(kind: .failure, message: "Записано, але SHA-256 образу не збігається з указаним — образ, ймовірно, пошкоджений")
                    }
                    let checked = verify ? ", перевірку пройдено" : ""
                    return OperationResult(kind: .success, message: "ГОТОВО — образ записано\(checked). Флешку можна виймати")
                }
            }
        }
    }

    /// «Порахувати»: SHA-256 of the selected image with progress (п.5.2).
    func computeChecksum() {
        guard canComputeChecksum, let image else { return }
        let token = CancelToken()
        let report: @MainActor (OperationProgress) -> Void = { [weak self] snapshot in
            guard let self, self.isRunning, !token.isCancelled else { return }
            self.progress = snapshot
        }
        begin(title: "Обчислення SHA-256", subject: image.fileName, token: token)
        operation = Task { [weak self] in
            do {
                let hash = try await Task.detached(priority: .userInitiated) {
                    let throttle = ProgressThrottle(phase: "Обчислення SHA-256…", total: image.sizeBytes, report: report)
                    return try Hashing.sha256(of: image.url, cancel: token, progress: throttle.update)
                }.value
                guard let self else { return }
                if self.image?.url == image.url { self.computedSHA256 = hash }
                self.log.info("SHA-256 \(image.fileName): \(hash)")
                switch self.checksumStatus {
                case .match:
                    self.finish(.success, "SHA-256 збігається ✓")
                case .mismatch:
                    self.finish(.failure, "SHA-256 не збігається — образ пошкоджений або це інший файл")
                default:
                    self.finish(.success, "SHA-256 обчислено")
                }
            } catch OperationError.cancelled {
                self?.finish(.cancelled, "Обчислення SHA-256 скасовано")
            } catch {
                self?.fail(error, disk: nil)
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
            return { try await job.run(); return nil }
        }
    }

    /// Shared flow: re-check → confirm → re-check → run → report (п.5.3, кроки 1–2, 11).
    private func runOperation(
        title: String,
        details: String,
        makeJob: (DiskInfo, CancelToken, @escaping @MainActor (OperationProgress) -> Void) -> () async throws -> OperationResult?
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
        begin(title: title, subject: confirmed.displayName, token: token, notify: true)
        operation = Task { [weak self] in
            do {
                if let outcome = try await work() {
                    self?.finish(outcome.kind, outcome.message)
                } else {
                    self?.finish(.success, "ГОТОВО — \(title.lowercased()) завершено")
                }
            } catch {
                if case .io? = error as? OperationError {
                    // DiskArbitration reports a pulled stick slightly after the I/O error.
                    try? await Task.sleep(nanoseconds: 800_000_000)
                }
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

    /// Whether the running operation should end with a system notification.
    private var notifyOnFinish = false

    private func begin(title: String, subject: String, token: CancelToken, notify: Bool = false) {
        log.info("\(title): \(subject)")
        notifyOnFinish = notify
        if notify { Notifier.shared.prepare() }
        cancelToken = token
        sleepAssertion = SleepAssertion(reason: "TuxFlash: \(title.lowercased())")
        result = nil
        progress = OperationProgress(phase: "Підготовка…", fraction: nil)
        isRunning = true
    }

    private func finish(_ kind: OperationResult.Kind, _ message: String) {
        isRunning = false
        operation = nil
        cancelToken = nil
        sleepAssertion?.release()
        sleepAssertion = nil
        progress = OperationProgress(phase: "", fraction: kind == .success ? 1 : nil)
        result = message.isEmpty ? nil : OperationResult(kind: kind, message: message)
        defer { notifyOnFinish = false }
        guard !message.isEmpty else { return }
        if notifyOnFinish {
            let title: String
            switch kind {
            case .success: title = "TuxFlash — готово"
            case .failure: title = "TuxFlash — помилка"
            case .cancelled: title = "TuxFlash — скасовано"
            }
            Notifier.shared.post(title: title, body: message)
        }
        switch kind {
        case .success: log.success(message)
        case .cancelled: log.warning(message)
        case .failure: log.error(message)
        }
    }

    private func fail(_ error: Error, disk: DiskInfo?) {
        log.info("Технічні деталі: \(String(reflecting: error))")
        let opError = Self.humanize((error as? OperationError) ?? .commandFailed(error.localizedDescription),
                                    diskStillPresent: disk.map { monitor.currentInfo(bsdName: $0.bsdName) != nil } ?? true)
        switch opError {
        case .authorizationCancelled:
            log.info("Авторизацію скасовано користувачем")
            finish(.cancelled, "") // back to the initial state, quietly
        case .cancelled:
            finish(.cancelled, opError.userMessage)
        default:
            finish(.failure, opError.userMessage)
        }
    }

    /// Maps low-level failures to the human messages of п.8.
    nonisolated static func humanize(_ error: OperationError, diskStillPresent: Bool) -> OperationError {
        switch error {
        case .io(_, _, let code) where code == ENXIO || code == ENODEV || !diskStillPresent:
            return .diskRemoved
        case .io(_, _, let code) where code == EROFS:
            return .writeProtected
        case .verificationFailed where !diskStillPresent:
            return .diskRemoved
        default:
            return error
        }
    }

    // MARK: Private

    private func refreshVisibleDisks() {
        visibleDisks = DiskFilter.visible(allDisks, showLargeDisks: showLargeDisks)
        isAdjustingSelection = true
        defer { isAdjustingSelection = false }
        if let id = selectedDiskID, !visibleDisks.contains(where: { $0.id == id }) {
            selectedDiskID = nil
            log.info("Обраний пристрій \(id) більше недоступний — вибір скинуто")
        }
        // A single stick is the obvious choice; the erase dialog still names it before anything happens.
        if selectedDiskID == nil, !isRunning, visibleDisks.count == 1, let only = visibleDisks.first {
            selectedDiskID = only.id
            log.info("Автоматично обрано єдиний пристрій: \(only.displayName)")
        }
    }
}
