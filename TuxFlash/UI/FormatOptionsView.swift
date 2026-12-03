import SwiftUI

struct FormatOptionsView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormRow("Схема розділів") {
                Picker("Схема розділів", selection: $state.partitionScheme) {
                    ForEach(PartitionScheme.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
                .help("MBR — найсумісніший; GPT — для сучасних UEFI-систем")
            }
            FormRow("Файлова система") {
                Picker("Файлова система", selection: $state.fileSystem) {
                    ForEach(FileSystem.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
                .help("FAT32 читає все, але файли до 4 ГБ; exFAT — без цього обмеження")
            }
            FormRow("Мітка тому") {
                HStack(spacing: 8) {
                    TextField("USB", text: Binding(
                        get: { state.volumeLabel },
                        set: { state.setVolumeLabel($0) }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
                    Text(counter)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .help(state.fileSystem == .fat32
                              ? "FAT32: до 11 символів, великі латинські літери, цифри й частина знаків"
                              : "exFAT: до 15 символів")
                }
            }
            FormRow("") {
                Toggle("Швидке форматування", isOn: $state.quickFormat)
                    .help("Якщо вимкнути, перед форматуванням увесь диск буде затерто нулями (довго)")
            }
            FormRow("Відновлення", alignment: .center) {
                HStack(spacing: 8) {
                    Button { state.restoreDrive() } label: {
                        Label("Відновити флешку", systemImage: "bandage")
                    }
                    .fixedSize()
                    .disabled(!state.canRestore)
                    .hoverLift()
                    Text("FAT32 · MBR · «USB»")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .help("Для флешок після запису Linux-образу, які macOS не може прочитати: "
                      + "затирає таблиці розділів і форматує у FAT32 (MBR) з міткою «USB»")
            }
        }
        .disabled(state.isRunning)
    }

    private var counter: String {
        let used = state.fileSystem == .fat32 ? state.volumeLabel.utf8.count : state.volumeLabel.utf16.count
        return "\(used)/\(state.fileSystem.maxLabelLength)"
    }
}
