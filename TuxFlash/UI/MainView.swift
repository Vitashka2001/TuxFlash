import SwiftUI

struct MainView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.openWindow) private var openWindow
    private let dropTargeted = State(initialValue: false)
    private let contentSize = State(initialValue: CGSize.zero)
    private let logHeight = State(initialValue: LogPanel.preferredHeight)

    /// Gap between rows. Rows carry it as bottom padding (not VStack spacing), so a
    /// collapsed drawer leaves no empty gap behind.
    private let rowGap: CGFloat = 10

    var body: some View {
        // The window, not SwiftUI, owns its size: WindowSizeFitter animates it to the
        // content with the top edge fixed. Color.clear always matches the window
        // exactly, so the content stays pinned to the top while the window is still
        // shorter than it (a flexible frame would grow and get centered instead).
        Color.clear
            .overlay(alignment: .top) {
                content
                    .alignsFormLabels()
                    .padding(16)
                    .frame(width: Self.width)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: ContentSizeKey.self, value: proxy.size)
                    })
            }
            .onPreferenceChange(ContentSizeKey.self) { size in
                contentSize.wrappedValue = size
                fitLogToScreen(contentHeight: size.height)
            }
            .clipped()
            .background(WindowSizeFitter(size: contentSize.wrappedValue))
            .background(WindowCloseGuard { state.confirmQuit() })
            .onDrop(of: [.fileURL], isTargeted: dropTargeted.projectedValue) { state.handleDrop($0) }
            .overlay { dropOverlay }
            .animation(.easeOut(duration: 0.15), value: dropTargeted.wrappedValue)
            #if DEBUG
            .task { await debugDemo() }
            #endif
    }

    /// The window cannot scroll or be resized, so on a short screen (1440×900 with the
    /// Dock, everything open) the log list gives up height to keep «Старт» on screen.
    private func fitLogToScreen(contentHeight: CGFloat) {
        guard state.logExpanded, var available = NSScreen.main?.visibleFrame.height else { return }
        #if DEBUG
        if let forced = ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_SCREEN_HEIGHT"].flatMap(Double.init) {
            available = CGFloat(forced)
        }
        #endif
        let titleBarAndMargin: CGFloat = 44
        let natural = contentHeight - logHeight.wrappedValue + LogPanel.preferredHeight
        let overflow = max(0, natural + titleBarAndMargin - available)
        let height = min(LogPanel.preferredHeight, max(LogPanel.minimumHeight, LogPanel.preferredHeight - overflow))
        if abs(height - logHeight.wrappedValue) > 1 { logHeight.wrappedValue = height }
    }

    #if DEBUG
    /// TUXFLASH_DEBUG_DEMO=1: cycles the drawers and the mode every 2 s, for
    /// screenshots of the animation without clicking.
    private func debugDemo() async {
        if ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_OPEN_GUIDE"] == "1" { openWindow(id: WindowID.guide) }
        // TUXFLASH_DEBUG_RETINA=1: move the windows to a 2x screen, for README screenshots.
        if ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_RETINA"] == "1",
           let screen = NSScreen.screens.max(by: { $0.backingScaleFactor < $1.backingScaleFactor }) {
            try? await Task.sleep(nanoseconds: 500_000_000)
            for (index, window) in NSApp.windows.filter(\.isVisible).enumerated() {
                let offset = CGFloat(index) * 40
                window.setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.minX + 60 + offset,
                                                    y: screen.visibleFrame.maxY - 40 - offset))
            }
        }
        guard ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_DEMO"] == "1" else { return }
        let steps: [@MainActor () -> Void] = [
            { state.advancedExpanded.toggle() },
            { state.logExpanded.toggle() },
            { state.mode = state.mode == .format ? .writeImage : .format },
        ]
        var index = 0
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            withAnimation(LayoutAnimation.swiftUI) { steps[index % steps.count]() }
            index += 1
        }
    }
    #endif

    static let width: CGFloat = 460

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader("Властивості пристрою")
                .padding(.bottom, rowGap)

            FormRow("Пристрій") { DevicePicker() }
                .padding(.bottom, rowGap)

            FormRow("Дія", alignment: .top) {
                Picker("Дія", selection: $state.mode.animation(LayoutAnimation.swiftUI)) {
                    Text("Записати образ").tag(AppState.Mode.writeImage)
                    Text("Форматувати").tag(AppState.Mode.format)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .disabled(state.isRunning)
            }
            .padding(.bottom, rowGap)

            SwitchReveal(showsFirst: state.mode == .writeImage) {
                ImagePicker().padding(.bottom, rowGap)
            } second: {
                VStack(alignment: .leading, spacing: rowGap) {
                    SectionHeader("Параметри форматування")
                    FormatOptionsView()
                        .alignsFormLabels()
                }
                .padding(.bottom, rowGap)
            }

            CollapsibleSection("Додаткові опції", isExpanded: $state.advancedExpanded) {
                AdvancedOptions()
            }
            .padding(.bottom, rowGap)

            CollapsibleSection("Журнал", isExpanded: $state.logExpanded) {
                LogPanel(listHeight: logHeight.wrappedValue)
            }
            .padding(.bottom, rowGap)

            SectionHeader("Статус")
                .padding(.bottom, rowGap)
            StatusBar()
                .padding(.bottom, rowGap)

            Divider()
                .padding(.vertical, 6)
            bottomBar
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button { openWindow(id: WindowID.guide) } label: {
                Label("Інструкція", systemImage: "questionmark.circle")
            }
            .hoverLift()
            .help(L("Як користуватися TuxFlash і як правильно записувати образи (⌘?)"))

            Spacer()

            if state.isRunning {
                Button { state.cancel() } label: { Text("Скасувати").frame(minWidth: 72) }
                    .keyboardShortcut(.cancelAction)
                    .disabled(!state.progress.isCancellable)
                    .hoverLift()
                    .help(state.progress.isCancellable ? L("Зупинити операцію") : L("Цей крок не можна перервати"))
            } else {
                Button { state.start() } label: { Text("Старт").frame(minWidth: 72) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!state.canStart)
                    .hoverLift()
                    .help(state.blockingIssue ?? L("Почати"))
            }
            Button { NSApp.terminate(nil) } label: { Text("Закрити").frame(minWidth: 72) }
                .disabled(state.isRunning)
                .hoverLift()
        }
    }

    @ViewBuilder
    private var dropOverlay: some View {
        if dropTargeted.wrappedValue && !state.isRunning {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 5]))
                .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    Label("Відпустіть, щоб обрати образ", systemImage: "arrow.down.doc")
                        .font(.headline)
                        .padding(10)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .padding(4)
                .allowsHitTesting(false)
        }
    }
}

/// Contents of «Додаткові опції».
private struct AdvancedOptions: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var languages = LanguageSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle("Показувати великі диски (понад 256 ГБ)", isOn: $state.showLargeDisks)
                .help(L("Зовнішні диски більші за 256 ГБ зазвичай не флешки — тому за замовчуванням приховані"))
                .disabled(state.isRunning)
            Reveal(state.mode == .writeImage) {
                Toggle("Перевіряти після запису", isOn: $state.verifyAfterWrite)
                    .help(L("Прочитати записане з флешки й порівняти SHA-256 з образом"))
                    .disabled(state.isRunning)
                    .padding(.top, 6)
            }
            HStack(spacing: 8) {
                Text("Мова інтерфейсу")
                Picker("Мова інтерфейсу", selection: Binding(
                    get: { languages.choice },
                    set: { languages.choose($0) }
                )) {
                    ForEach(AppLanguage.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .disabled(state.isRunning)
            }
            .padding(.top, 8)
        }
        .padding(.leading, 18)
    }
}
