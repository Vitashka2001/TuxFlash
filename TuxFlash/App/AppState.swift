import AppKit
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
        /// Whole disk the file lies on (`disk5`), to refuse writing a stick onto itself.
        var wholeDisk: String? = nil
        var fileName: String { url.lastPathComponent }
    }

    // MARK: Device
    @Published private(set) var visibleDisks: [DiskInfo] = []
    @Published var selectedDiskID: String? {
        didSet {
            if selectedDiskID != oldValue && !isAdjustingSelection { result = nil }
            if selectedDiskID != oldValue { refreshUsage() }
        }
    }
    /// Used / free space of the selected stick, for the bar under the device list.
    @Published private(set) var selectedDiskUsage: DiskUsage?
    /// Free space changes without any DiskArbitration event (files copied in Finder).
    private var usageTimer: Timer?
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

    // MARK: Drawers (remembered between launches)
    @Published var advancedExpanded = UserDefaults.standard.bool(forKey: "advancedOptionsExpanded") {
        didSet { UserDefaults.standard.set(advancedExpanded, forKey: "advancedOptionsExpanded") }
    }
    @Published var logExpanded = UserDefaults.standard.bool(forKey: "logExpanded") {
        didSet { UserDefaults.standard.set(logExpanded, forKey: "logExpanded") }
    }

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
    /// The ⏏ button is working (eject can take a few seconds).
    @Published private(set) var isEjecting = false
    @Published private(set) var progress = OperationProgress(phase: "")
    /// Outcome of the last operation. It does not hang around forever:
    /// * «можна виймати» after an eject (button or end of writing) stays until the
    ///   stick is physically pulled out (60 s at most);
    /// * other successes disappear after 10 s;
    /// * errors and cancellations stay until something changes: a stick is
    ///   plugged in or pulled out, another device or mode is chosen, a new operation.
    @Published private(set) var result: OperationResult? {
        didSet { resultChanged() }
    }
    private var resultExpiry: Task<Void, Never>?
    private var resultSetAt = Date.distantPast
    /// Watches the USB device of the stick the last operation (or eject) touched.
    private var unplugWatcher: UnplugWatcher?
    /// The stick was ejected (or left unmounted after writing) and the message says it can be pulled out.
    private var awaitingUnplug = false
    /// After writing, the stick stays connected but its new partitions must not be
    /// mounted: this block is held until the stick is pulled out, another operation
    /// or an eject starts, or a couple of minutes pass (macOS mounts a disk only when
    /// it appears, so releasing it later does not mount anything).
    private var heldMountBlock: MountBlocker?
    private var heldMountBlockExpiry: Task<Void, Never>?
    private var heldMountBlockDisk: String?
    /// Bumped on every image pick, so a slow inspection that finishes late is ignored.
    private var imagePickGeneration = 0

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
            guard let self else { return }
            let names = Set(disks.map(\.bsdName))
            let arrived = names.subtracting(self.allDisks.map(\.bsdName))
            let departed = Set(self.allDisks.map(\.bsdName)).subtracting(names)
            self.allDisks = disks
            if let held = self.heldMountBlockDisk, departed.contains(held) { self.stickWasRemoved() }
            self.refreshVisibleDisks()
            if !arrived.isEmpty { self.diskArrived() }
            self.refreshUsage()
        }
        monitor.onPartitionsChange = { [weak self] in self?.refreshUsage() }
        monitor.start()
        usageTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NSApp.isActive, self.selectedDiskUsage?.hasMountedVolume == true else { return }
                self.refreshUsage()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshUsage() }
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        log.info(L("TuxFlash %@ запущено, macOS %@", version, ProcessInfo.processInfo.operatingSystemVersionString))
        Self.current = self
        #if DEBUG
        // UI checks without clicking: TUXFLASH_DEBUG_MODE=format
        let env = ProcessInfo.processInfo.environment
        if env["TUXFLASH_DEBUG_MODE"] == "format" { mode = .format }
        // TUXFLASH_DEBUG_DRAWERS=log,advanced | none
        if let drawers = env["TUXFLASH_DEBUG_DRAWERS"] {
            logExpanded = drawers.contains("log")
            advancedExpanded = drawers.contains("advanced")
        }
        #endif
    }

    var selectedDisk: DiskInfo? {
        guard let id = selectedDiskID else { return nil }
        return visibleDisks.first { $0.id == id }
    }

    /// The first reason «Старт» must stay disabled, or nil when ready.
    var blockingIssue: String? {
        guard let disk = selectedDisk else { return L("Оберіть пристрій") }
        if !disk.isWritable { return L("Флешка захищена від запису") }
        switch mode {
        case .writeImage:
            guard let image else { return L("Оберіть образ") }
            if let reason = image.report.blockingReason { return reason }
            if checksumStatus == .invalid { return L("SHA-256 має містити 64 шістнадцяткові символи") }
            if image.sizeBytes == 0 { return L("Файл образу порожній") }
            if image.sizeBytes > disk.sizeBytes {
                return L("Образ (%@) більший за флешку (%@)", ByteFormat.size(image.sizeBytes), ByteFormat.size(disk.sizeBytes))
            }
            if image.wholeDisk == disk.bsdName {
                return L("Образ лежить на цій самій флешці — скопіюйте його на Mac")
            }
        case .format:
            if let problem = VolumeLabel.validate(volumeLabel, for: fileSystem) { return problem.message }
        }
        return nil
    }

    var canStart: Bool { !isRunning && !isEjecting && blockingIssue == nil }

    /// Pasted checksum vs. the computed one (п.5.2).
    var checksumStatus: ChecksumStatus {
        ChecksumStatus(expected: expectedSHA256, computed: computedSHA256)
    }

    var canComputeChecksum: Bool { !isRunning && !isEjecting && image != nil }

    /// Status line shown when nothing is running.
    var idleStatus: String { blockingIssue ?? L("Готово до запуску") }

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
                    self.log.warning(L("Перетягнуто непідтримуваний файл: %@", url.lastPathComponent))
                    self.result = OperationResult(kind: .failure, message: L("Підтримуються лише образи .iso та .img"))
                    return
                }
                self.mode = .writeImage
                self.selectImage(at: url)
            }
        }
        return true
    }

    func selectImage(at url: URL) {
        guard !isRunning else { return }
        imagePickGeneration += 1
        let generation = imagePickGeneration
        Task {
            do {
                let (size, report) = try await Task.detached(priority: .userInitiated) { () throws -> (Int64, ImageReport) in
                    let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                    guard values.isRegularFile == true, let size = values.fileSize else {
                        throw OperationError.imageRead(L("%@ — не звичайний файл", url.lastPathComponent))
                    }
                    return (Int64(size), try ImageInspector.inspect(url: url))
                }.value
                guard generation == imagePickGeneration, !isRunning else { return }
                image = SelectedImage(url: url, sizeBytes: size, report: report,
                                      wholeDisk: SystemDisk.mountedDeviceBSDName(for: url.path).flatMap(SystemDisk.wholeDiskName))
                computedSHA256 = nil
                result = nil
                log.info(L("Обрано образ: %@ (%@), тип: %@, мітка: %@", url.lastPathComponent, ByteFormat.size(size),
                           report.typeDescription, report.volumeLabel ?? "—"))
                if let reason = report.blockingReason { log.warning(reason) }
                if let warning = report.warning { log.warning(warning) }
            } catch {
                guard generation == imagePickGeneration, !isRunning else { return }
                let message = (error as? OperationError)?.userMessage ?? error.localizedDescription
                log.error(L("Не вдалося відкрити образ %@: %@", url.lastPathComponent, message))
                result = OperationResult(kind: .failure, message: message)
            }
        }
    }

    /// Eject button next to the device list.
    func ejectSelectedDisk() {
        guard !isRunning, !isEjecting, let disk = selectedDisk else { return }
        isEjecting = true
        releaseHeldMountBlock()
        result = nil
        watchUnplug(of: disk)
        Task {
            defer { isEjecting = false }
            log.info(L("Вилучення %@", disk.displayName))
            let client = DiskUtilClient(log: log)
            var outcome = await client.eject(disk)
            if outcome?.succeeded != true, monitor.currentInfo(bsdName: disk.bsdName) != nil {
                // Usually a volume busy for a moment (Spotlight, a Finder window).
                log.warning(L("Вилучення не вдалося — пробую ще раз із примусовим відмонтуванням"))
                try? await client.unmountDisk(disk)
                outcome = await client.eject(disk)
            }
            // DiskArbitration reports the disappearance a little after diskutil returns.
            for _ in 0..<30 where monitor.currentInfo(bsdName: disk.bsdName) != nil {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            if monitor.currentInfo(bsdName: disk.bsdName) == nil || outcome?.succeeded == true {
                awaitingUnplug = unplugWatcher != nil
                result = OperationResult(kind: .success, message: L("Флешку вилучено — її можна виймати"))
            } else {
                let reason = outcome?.lastLine ?? ""
                log.error(L("Не вдалося вилучити флешку: %@", reason))
                result = OperationResult(kind: .failure, message: L("Не вдалося вилучити флешку: %@", reason))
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
            let details = L("Буде створено %@ + %@, мітка «%@»", partitionScheme.title, fileSystem.title, volumeLabel)
                + (quickFormat ? "." : L(", а перед цим увесь диск буде затерто нулями (це довго)."))
            runFormat(kind, title: L("Форматування"), details: details,
                      success: L("Готово — флешку відформатовано (%@, %@)", fileSystem.title, partitionScheme.title))
        case .writeImage:
            guard let image else { return }
            var details = L("Образ %@ (%@) буде записано побайтово.", image.fileName, ByteFormat.size(image.sizeBytes))
            if let warning = image.report.warning { details += "\n\n⚠️ \(warning)." }
            if checksumStatus == .mismatch {
                guard Dialogs.confirmChecksumMismatch() else { return }
                log.warning(L("Запис попри розбіжність SHA-256 (підтверджено користувачем)"))
            }
            let expected = Hashing.normalizeSHA256(expectedSHA256)
            let verify = verifyAfterWrite
            runOperation(title: L("Запис образу"), details: details, awaitsUnplug: true) { disk, token, report in
                let job = WriteJob(disk: disk, image: image.url, imageSize: image.sizeBytes, verify: verify,
                                   log: self.log, cancel: token, onProgress: report)
                return { [weak self] in
                    try await job.run()
                    self?.holdMountBlock(job.mountBlock, for: disk.bsdName)
                    guard let hash = job.imageSHA256 else { return nil }
                    if job.verificationCancelled {
                        return OperationResult(kind: .cancelled, message: L("Образ записано, але перевірку скасовано — флешкою, найімовірніше, можна користуватися"))
                    }
                    if self?.image?.url == image.url { self?.computedSHA256 = hash }
                    if let expected, expected != hash {
                        return OperationResult(kind: .failure, message: L("Записано, але SHA-256 образу не збігається з указаним — образ, ймовірно, пошкоджений"))
                    }
                    let checked = verify ? L(", перевірку пройдено") : ""
                    // Ready for the next job: a new image, possibly for another stick.
                    if self?.image?.url == image.url { self?.clearImage() }
                    return OperationResult(kind: .success, message: L("Готово — образ записано%@. Флешку можна виймати", checked))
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
        begin(title: L("Обчислення SHA-256"), subject: image.fileName, token: token)
        operation = Task { [weak self] in
            do {
                let hash = try await Task.detached(priority: .userInitiated) {
                    let throttle = ProgressThrottle(phase: L("Обчислення SHA-256…"), total: image.sizeBytes, report: report)
                    return try Hashing.sha256(of: image.url, cancel: token, progress: throttle.update)
                }.value
                guard let self else { return }
                if self.image?.url == image.url { self.computedSHA256 = hash }
                self.log.info("SHA-256 \(image.fileName): \(hash)")
                switch self.checksumStatus {
                case .match:
                    self.finish(.success, L("SHA-256 збігається ✓"))
                case .mismatch:
                    self.finish(.failure, L("SHA-256 не збігається — образ пошкоджений або це інший файл"))
                default:
                    self.finish(.success, L("SHA-256 обчислено"))
                }
            } catch OperationError.cancelled {
                self?.finish(.cancelled, L("Обчислення SHA-256 скасовано"))
            } catch {
                self?.fail(error, disk: nil)
            }
        }
    }

    /// «Відновити флешку»: wipe both edges + FAT32 / MBR / `USB` in one click.
    func restoreDrive() {
        guard canRestore else { return }
        runFormat(.restore, title: L("Відновлення флешки"),
                  details: L("Таблиці розділів буде затерто, а флешку відформатовано у FAT32 (MBR) з міткою «USB»."),
                  success: L("Готово — флешку відновлено: FAT32, мітка «USB»"))
    }

    var canRestore: Bool { !isRunning && !isEjecting && selectedDisk?.isWritable == true }

    func cancel() {
        guard isRunning, progress.isCancellable else { return }
        log.warning(L("Скасування на запит користувача"))
        cancelToken?.cancel()
        progress.phase = L("Скасування…")
        progress.isCancellable = false
    }

    /// Called on quit: stops the running operation if the user agrees.
    func confirmQuit() -> Bool {
        guard isRunning, !quitConfirmed else { return true }
        guard Dialogs.confirmQuitDuringOperation() else { return false }
        log.warning(L("Програму закрито під час операції"))
        quitConfirmed = true
        cancelToken?.cancel()
        return true
    }

    /// Set once the user agreed to abort, so closing the window and then
    /// terminating the app does not ask twice.
    private var quitConfirmed = false

    // MARK: Operation flow

    private func runFormat(_ kind: FormatJob.Kind, title: String, details: String, success: String) {
        runOperation(title: title, details: details) { disk, token, report in
            let job = FormatJob(disk: disk, kind: kind, log: self.log, cancel: token, onProgress: report)
            return { try await job.run(); return OperationResult(kind: .success, message: success) }
        }
    }

    /// Shared flow: re-check → confirm → re-check → run → report (п.5.3, кроки 1–2, 11).
    private func runOperation(
        title: String,
        details: String,
        awaitsUnplug: Bool = false,
        makeJob: (DiskInfo, CancelToken, @escaping @MainActor (OperationProgress) -> Void) -> () async throws -> OperationResult?
    ) {
        guard let disk = verifiedSelection() else { return }
        guard Dialogs.confirmErase(disk, details: details) else {
            log.info(L("%@: скасовано в діалозі підтвердження", title))
            return
        }
        // The stick could have been swapped while the dialog was open.
        guard let confirmed = verifiedSelection() else { return }
        guard confirmed.isSameDevice(as: disk) else {
            log.error(L("Повторна перевірка: %@ змінився або зник", disk.bsdName))
            result = OperationResult(kind: .failure, message: OperationError.diskChanged.userMessage)
            return
        }

        let token = CancelToken()
        let work = makeJob(confirmed, token) { [weak self] snapshot in
            guard let self, self.isRunning, !token.isCancelled else { return }
            self.progress = snapshot
        }
        begin(title: title, subject: confirmed.displayName, token: token, notify: true)
        watchUnplug(of: confirmed)
        operation = Task { [weak self] in
            do {
                if let outcome = try await work() {
                    if awaitsUnplug, outcome.kind == .success, let self {
                        self.awaitingUnplug = self.unplugWatcher != nil
                    }
                    self?.finish(outcome.kind, outcome.message)
                } else {
                    self?.finish(.success, L("Готово — %@ завершено", title.lowercased()))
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
            log.error(L("Повторна перевірка: %@ змінився або зник", selected.bsdName))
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
        awaitingUnplug = false
        releaseHeldMountBlock()
        log.info("\(title): \(subject)")
        notifyOnFinish = notify
        if notify { Notifier.shared.prepare() }
        cancelToken = token
        sleepAssertion = SleepAssertion(reason: "TuxFlash: \(title.lowercased())")
        result = nil
        progress = OperationProgress(phase: L("Підготовка…"), fraction: nil)
        isRunning = true
    }

    private func finish(_ kind: OperationResult.Kind, _ message: String) {
        isRunning = false
        quitConfirmed = false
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
            case .success: title = L("TuxFlash — готово")
            case .failure: title = L("TuxFlash — помилка")
            case .cancelled: title = L("TuxFlash — скасовано")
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
        log.info(L("Технічні деталі: %@", String(reflecting: error)))
        let opError = Self.humanize((error as? OperationError) ?? .commandFailed(error.localizedDescription),
                                    diskStillPresent: disk.map { monitor.currentInfo(bsdName: $0.bsdName) != nil } ?? true)
        switch opError {
        case .authorizationCancelled:
            log.info(L("Авторизацію скасовано користувачем"))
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

    // MARK: Result lifetime

    private func resultChanged() {
        resultExpiry?.cancel()
        resultExpiry = nil
        guard let result else {
            awaitingUnplug = false
            // Also empty the (green / red) progress bar of the finished operation.
            if !isRunning { progress = OperationProgress(phase: "") }
            return
        }
        resultSetAt = Date()
        guard result.kind == .success else { return }
        let seconds: UInt64 = awaitingUnplug ? 60 : 10
        resultExpiry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled, let self, !self.isRunning, self.result == result else { return }
            self.result = nil
        }
    }

    private func clearImage() {
        image = nil
        expectedSHA256 = ""
        computedSHA256 = nil
    }

    /// The stick of the last result is gone (USB unplug, or its disk vanished — an SD
    /// card pulled from a reader that stays connected).
    private func stickWasRemoved() {
        releaseHeldMountBlock()
        if !isRunning { result = nil }
    }

    private func holdMountBlock(_ block: MountBlocker?, for bsdName: String) {
        releaseHeldMountBlock()
        guard let block else { return }
        heldMountBlock = block
        heldMountBlockDisk = bsdName
        heldMountBlockExpiry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120 * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.releaseHeldMountBlock()
        }
    }

    private func releaseHeldMountBlock() {
        heldMountBlockExpiry?.cancel()
        heldMountBlockExpiry = nil
        heldMountBlock?.release()
        heldMountBlock = nil
        heldMountBlockDisk = nil
    }

    private func watchUnplug(of disk: DiskInfo) {
        unplugWatcher = UnplugWatcher(bsdName: disk.bsdName) { [weak self] in
            guard let self else { return }
            // Not inside IOKit's own callback: the watcher's deinit destroys the port it runs on.
            DispatchQueue.main.async { self.unplugWatcher = nil }
            self.log.info(L("Флешку від'єднано від комп'ютера"))
            self.stickWasRemoved()
        }
    }

    /// A stick plugged in (again) starts a new story: the old message goes.
    /// Ignored right after a result appears — erasing makes the disk re-appear.
    private func diskArrived() {
        guard !isRunning, result != nil, Date().timeIntervalSince(resultSetAt) > 3 else { return }
        result = nil
    }

    // MARK: Private

    private func refreshUsage() {
        var usage: DiskUsage?
        if let disk = selectedDisk {
            usage = DiskUsage.make(diskSize: disk.sizeBytes, partitions: monitor.partitions(of: disk.bsdName), space: VolumeSpace.of)
        }
        if usage != selectedDiskUsage { selectedDiskUsage = usage }
    }

    private func refreshVisibleDisks() {
        visibleDisks = DiskFilter.visible(allDisks, showLargeDisks: showLargeDisks)
        isAdjustingSelection = true
        defer { isAdjustingSelection = false }
        if let id = selectedDiskID, !visibleDisks.contains(where: { $0.id == id }) {
            selectedDiskID = nil
            log.info(L("Обраний пристрій %@ більше недоступний — вибір скинуто", id))
        }
        // A single stick is the obvious choice; the erase dialog still names it before anything happens.
        if selectedDiskID == nil, !isRunning, visibleDisks.count == 1, let only = visibleDisks.first {
            selectedDiskID = only.id
            log.info(L("Автоматично обрано єдиний пристрій: %@", only.displayName))
        }
    }
}
