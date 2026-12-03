import SwiftUI

struct MainView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.openWindow) private var openWindow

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

            DisclosureGroup("Додаткові опції", isExpanded: $state.showAdvancedOptions) {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Показувати великі диски (понад 256 ГБ)", isOn: $state.showLargeDisks)
                    Toggle("Перевіряти після запису", isOn: $state.verifyAfterWrite)
                }
                .padding(.top, 6)
                .padding(.leading, FormRowLayout.labelWidth)
                .disabled(state.isRunning)
            }

            if state.mode == .format {
                SectionHeader("Параметри форматування")
                FormatOptionsView()
            }

            SectionHeader("Статус")
            StatusBar()

            Spacer(minLength: 0)

            Divider()
            HStack {
                Button("Журнал") { openWindow(id: WindowID.log) }
                Spacer()
                if state.isRunning {
                    Button("СКАСУВАТИ") { state.cancel() }
                        .keyboardShortcut(.cancelAction)
                        .disabled(!state.progress.isCancellable)
                } else {
                    Button("СТАРТ") { state.start() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!state.canStart)
                }
                Button("ЗАКРИТИ") { NSApp.terminate(nil) }
                    .disabled(state.isRunning)
            }
            .controlSize(.large)
        }
        .padding(16)
        .frame(width: 460, height: 620, alignment: .top)
        .background(WindowCloseGuard { state.confirmQuit() })
        .onDrop(of: [.fileURL], isTargeted: $state.isDropTargeted) { state.handleDrop($0) }
        .overlay {
            if state.isDropTargeted && !state.isRunning {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 5]))
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Bold section title followed by a hairline, in the spirit of classic imaging tools.
struct SectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.headline)
            VStack { Divider() }
        }
        .padding(.top, 4)
    }
}

enum FormRowLayout {
    static let labelWidth: CGFloat = 110
}

/// Fixed-width label column + control, so all rows line up.
struct FormRow<Content: View>: View {
    let label: String
    let alignment: VerticalAlignment
    @ViewBuilder let content: Content

    init(_ label: String, alignment: VerticalAlignment = .firstTextBaseline, @ViewBuilder content: () -> Content) {
        self.label = label
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        HStack(alignment: alignment, spacing: 8) {
            Text(label)
                .frame(width: FormRowLayout.labelWidth, alignment: .leading)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
