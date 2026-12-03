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
        var fileName: String { url.lastPathComponent }
    }

    // MARK: Device
    @Published private(set) var visibleDisks: [DiskInfo] = []
    @Published var selectedDiskID: String?
    @Published var showLargeDisks = false {
        didSet { refreshVisibleDisks() }
    }

    // MARK: Mode & image
    @Published var mode: Mode = .writeImage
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
    @Published private(set) var isRunning = false
    @Published private(set) var statusText = "Оберіть пристрій"
    @Published private(set) var progress: Double?
    @Published private(set) var progressDetail = ""

    let log: LogStore
    private let monitor: DiskMonitor
    private var allDisks: [DiskInfo] = []

    init(log: LogStore) {
        self.log = log
        self.monitor = DiskMonitor(log: log)
        monitor.onChange = { [weak self] disks in
            self?.allDisks = disks
            self?.refreshVisibleDisks()
        }
        monitor.start()
        log.info("TuxFlash запущено")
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
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values.isRegularFile == true, let size = values.fileSize else {
                log.error("Не вдалося прочитати образ: \(url.path)")
                return
            }
            image = SelectedImage(url: url, sizeBytes: Int64(size))
            log.info("Обрано образ: \(url.lastPathComponent) (\(ByteFormat.size(Int64(size))))")
        } catch {
            log.error("Не вдалося відкрити образ \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    func setVolumeLabel(_ text: String) {
        let clean = VolumeLabel.sanitize(text, for: fileSystem)
        if clean != volumeLabel { volumeLabel = clean }
    }

    func start() {
        guard canStart else { return }
        // Stage 1 skeleton: the operations themselves arrive in stages 2–3.
        let what = mode == .writeImage ? "Запис образу" : "Форматування"
        log.warning("\(what) ще не реалізовано у цій збірці")
        statusText = "\(what) з'явиться в наступних етапах"
    }

    func cancel() {
        guard isRunning else { return }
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
