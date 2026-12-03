import SwiftUI

struct FormatOptionsView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormRow("Схема розділів") {
                Picker("Схема розділів", selection: $state.partitionScheme) {
                    ForEach(PartitionScheme.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 120)
            }
            FormRow("Файлова система") {
                Picker("Файлова система", selection: $state.fileSystem) {
                    ForEach(FileSystem.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 120)
            }
            FormRow("Мітка тому") {
                TextField("USB", text: Binding(
                    get: { state.volumeLabel },
                    set: { state.setVolumeLabel($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(width: 180)
                .help("\(state.fileSystem.title): до \(state.fileSystem.maxLabelLength) символів")
            }
            FormRow("") {
                Toggle("Швидке форматування", isOn: $state.quickFormat)
            }
        }
        .disabled(state.isRunning)
    }
}
