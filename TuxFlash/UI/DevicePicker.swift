import SwiftUI

struct DevicePicker: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Picker("Пристрій", selection: $state.selectedDiskID) {
                    Text(state.visibleDisks.isEmpty ? L("Флешок не знайдено — вставте флешку") : L("Оберіть пристрій…"))
                        .tag(String?.none)
                    ForEach(state.visibleDisks) { disk in
                        Text(disk.displayName).tag(String?.some(disk.id))
                    }
                }
                .labelsHidden()
                .disabled(state.isRunning || state.isEjecting || state.visibleDisks.isEmpty)

                Button { state.ejectSelectedDisk() } label: {
                    ZStack {
                        if state.isEjecting {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "eject")
                        }
                    }
                    // The whole square is the click target, not just the thin glyph.
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .hoverHighlight(padding: 0)
                .disabled(state.isRunning || state.isEjecting || state.selectedDisk == nil)
                .help(L("Безпечно вилучити флешку"))
            }
            if let disk = state.selectedDisk {
                Text(caption(disk))
                    .font(.caption)
                    .foregroundStyle(disk.isWritable ? Color.secondary : Color.orange)
                    .lineLimit(1)
                    .help(L("%@ байт; у списку — у двійкових ГБ (по 1024³ байт)", disk.sizeBytes.formatted(.number)))
            }
        }
    }

    /// `USB · знімний · 61,5 ГБ на упаковці`
    private func caption(_ disk: DiskInfo) -> String {
        var parts: [String] = []
        if !disk.busProtocol.isEmpty { parts.append(disk.busProtocol) }
        if disk.isRemovable { parts.append(L("знімний")) }
        if !disk.isWritable { parts.append(L("захищена від запису")) }
        parts.append(L("%@ ГБ на упаковці", ByteFormat.decimal(Double(disk.sizeBytes) / 1e9)))
        return parts.joined(separator: " · ")
    }
}
