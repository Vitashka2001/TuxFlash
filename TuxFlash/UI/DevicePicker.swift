import SwiftUI

struct DevicePicker: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Picker("Пристрій", selection: $state.selectedDiskID) {
                    Text(state.visibleDisks.isEmpty ? "Флешок не знайдено — вставте флешку" : "Оберіть пристрій…")
                        .tag(String?.none)
                    ForEach(state.visibleDisks) { disk in
                        Text(disk.displayName).tag(String?.some(disk.id))
                    }
                }
                .labelsHidden()
                .disabled(state.isRunning || state.visibleDisks.isEmpty)

                Button { state.ejectSelectedDisk() } label: {
                    Image(systemName: "eject")
                        .frame(width: 16)
                }
                .buttonStyle(.borderless)
                .hoverHighlight()
                .disabled(state.isRunning || state.selectedDisk == nil)
                .help("Безпечно вилучити флешку")
            }
            if let disk = state.selectedDisk {
                Text(caption(disk))
                    .font(.caption)
                    .foregroundStyle(disk.isWritable ? Color.secondary : Color.orange)
                    .lineLimit(1)
                    .help("\(disk.sizeBytes.formatted(.number.grouping(.automatic).locale(Locale(identifier: "uk_UA")))) байт; "
                          + "у списку — у двійкових ГБ, як рахує macOS у Finder до 10.6 і Rufus")
            }
        }
    }

    /// `USB · знімний · 61,5 ГБ на упаковці`
    private func caption(_ disk: DiskInfo) -> String {
        var parts: [String] = []
        if !disk.busProtocol.isEmpty { parts.append(disk.busProtocol) }
        if disk.isRemovable { parts.append("знімний") }
        if !disk.isWritable { parts.append("захищена від запису") }
        let decimal = String(format: "%.1f", Double(disk.sizeBytes) / 1e9).replacingOccurrences(of: ".", with: ",")
        parts.append("\(decimal) ГБ на упаковці")
        return parts.joined(separator: " · ")
    }
}
