import SwiftUI

struct StatusBar: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if state.isRunning && state.progress.fraction == nil {
                    ProgressView().progressViewStyle(.linear) // indeterminate
                } else {
                    ProgressView(value: state.progress.fraction ?? 0).progressViewStyle(.linear)
                }
                Text(percentText)
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
            Text(statusLine)
                .foregroundStyle(statusColor)
                .fixedSize(horizontal: false, vertical: true)
            Text(state.isRunning ? state.progress.detail : " ")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var statusLine: String {
        if state.isRunning { return state.progress.phase }
        if let result = state.result { return result.message }
        return state.idleStatus
    }

    private var statusColor: Color {
        if state.isRunning { return .primary }
        switch state.result?.kind {
        case .success?: return .green
        case .failure?: return .red
        case .cancelled?: return .orange
        case nil: return state.blockingIssue == nil ? .primary : .secondary
        }
    }

    private var percentText: String {
        guard let fraction = state.progress.fraction else { return "" }
        return "\(Int((fraction * 100).rounded()))%"
    }
}
