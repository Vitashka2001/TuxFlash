import SwiftUI

struct MainView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.openWindow) private var openWindow
    private let dropTargeted = State(initialValue: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Властивості пристрою")

            FormRow("Пристрій") { DevicePicker() }

            FormRow("Дія", alignment: .top) {
                Picker("Дія", selection: $state.mode) {
                    Text("Записати образ").tag(AppState.Mode.writeImage)
                    Text("Форматувати").tag(AppState.Mode.format)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .disabled(state.isRunning)
            }

            if state.mode == .writeImage {
                ImagePicker()
            }

            CollapsibleSection("Додаткові опції", storageKey: "advancedOptionsExpanded", summary: advancedSummary) {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Показувати великі диски (понад 256 ГБ)", isOn: $state.showLargeDisks)
                        .help("Зовнішні диски більші за 256 ГБ зазвичай не флешки — тому за замовчуванням приховані")
                    if state.mode == .writeImage {
                        Toggle("Перевіряти після запису", isOn: $state.verifyAfterWrite)
                            .help("Прочитати записане з флешки й порівняти SHA-256 з образом")
                    }
                }
                .padding(.leading, 18)
                .disabled(state.isRunning)
            }

            if state.mode == .format {
                SectionHeader("Параметри форматування")
                FormatOptionsView()
            }

            SectionHeader("Статус")
            StatusBar()

            Divider()
                .padding(.top, 6)
            HStack(spacing: 10) {
                Button { openWindow(id: WindowID.log) } label: {
                    Label("Журнал", systemImage: "list.bullet.rectangle")
                }
                .hoverLift()
                .help("Журнал операцій: команди, вивід diskutil, помилки (⌘L)")
                .keyboardShortcut("l", modifiers: .command)

                Spacer()

                if state.isRunning {
                    Button("СКАСУВАТИ") { state.cancel() }
                        .keyboardShortcut(.cancelAction)
                        .disabled(!state.progress.isCancellable)
                        .hoverLift()
                        .help(state.progress.isCancellable ? "Зупинити операцію" : "Цей крок не можна перервати")
                } else {
                    Button("СТАРТ") { state.start() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .disabled(!state.canStart)
                        .hoverLift()
                        .help(state.blockingIssue ?? "Почати")
                }
                Button("ЗАКРИТИ") { NSApp.terminate(nil) }
                    .disabled(state.isRunning)
                    .hoverLift()
            }
            .controlSize(.large)
        }
        .padding(16)
        .frame(width: 460, alignment: .top)
        // The window follows the content: collapsing a section shrinks it.
        .fixedSize(horizontal: false, vertical: true)
        .background(WindowCloseGuard { state.confirmQuit() })
        .onDrop(of: [.fileURL], isTargeted: dropTargeted.projectedValue) { state.handleDrop($0) }
        .overlay {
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
        .animation(.easeOut(duration: 0.15), value: dropTargeted.wrappedValue)
        .animation(.easeOut(duration: 0.2), value: state.mode)
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["TUXFLASH_DEBUG_OPEN_LOG"] == "1" { openWindow(id: WindowID.log) }
        }
        #endif
    }

    private var advancedSummary: String {
        [
            state.mode == .writeImage ? (state.verifyAfterWrite ? "перевірка після запису" : "без перевірки") : nil,
            state.showLargeDisks ? "великі диски показано" : (state.mode == .format ? "великі диски приховано" : nil),
        ].compactMap { $0 }.joined(separator: " · ")
    }
}
