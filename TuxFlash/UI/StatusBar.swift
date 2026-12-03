import SwiftUI

struct StatusBar: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                ProgressView(value: state.progress ?? 0)
                    .progressViewStyle(.linear)
                Text(percentText)
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
            Text(state.isRunning ? state.statusText : state.idleStatus)
                .foregroundStyle(state.blockingIssue == nil || state.isRunning ? .primary : .secondary)
            if !state.progressDetail.isEmpty {
                Text(state.progressDetail)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var percentText: String {
        guard let p = state.progress else { return "" }
        return "\(Int((p * 100).rounded()))%"
    }
}
