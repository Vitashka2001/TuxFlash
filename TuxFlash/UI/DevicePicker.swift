import SwiftUI

struct DevicePicker: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        Picker("Пристрій", selection: $state.selectedDiskID) {
            Text(state.visibleDisks.isEmpty ? "Флешок не знайдено" : "Оберіть пристрій…")
                .tag(String?.none)
            ForEach(state.visibleDisks) { disk in
                Text(disk.displayName).tag(String?.some(disk.id))
            }
        }
        .labelsHidden()
        .disabled(state.isRunning || state.visibleDisks.isEmpty)
    }
}
