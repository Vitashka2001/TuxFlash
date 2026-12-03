import SwiftUI

struct StatusBar: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if state.isRunning && state.progress.fraction == nil {
                    ProgressView().progressViewStyle(.linear) // indeterminate
                } else {
                    ProgressBar(fraction: state.progress.fraction ?? 0, tint: barTint)
                }
                Text(percentText)
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
            // Icon and text are one Text with `.identity`: the line swaps instantly but
            // still glides with the block. Separate views would cross-fade during a
            // layout animation (switching the mode) and leave a ghost behind.
            statusText
                .foregroundStyle(statusColor)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .contentTransition(.identity)
            Text(state.isRunning ? state.progress.detail : " ")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .animation(.easeOut(duration: 0.2), value: state.result)
    }

    private var statusText: Text {
        guard let symbol else { return Text(statusLine) }
        return Text(Image(systemName: symbol)) + Text(verbatim: "  ") + Text(statusLine)
    }

    private var statusLine: String {
        if state.isRunning { return state.progress.phase }
        if let result = state.result { return result.message }
        return state.idleStatus
    }

    private var symbol: String? {
        if state.isRunning { return nil }
        switch state.result?.kind {
        case .success?: return "checkmark.circle.fill"
        case .failure?: return "xmark.octagon.fill"
        case .cancelled?: return "exclamationmark.triangle.fill"
        case nil: return state.blockingIssue == nil ? "checkmark.circle" : "info.circle"
        }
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

    private var barTint: Color {
        switch state.result?.kind {
        case .failure?: return .red
        case .cancelled?: return .orange
        case .success?: return .green
        case nil: return .accentColor
        }
    }

    private var percentText: String {
        guard let fraction = state.progress.fraction else { return "" }
        return "\(Int((fraction * 100).rounded()))%"
    }
}

/// Thin capsule bar: empty when idle (no stray dot like a zero-value ProgressView).
private struct ProgressBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                if fraction > 0 {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(6, geometry.size.width * min(fraction, 1)))
                }
            }
        }
        .frame(height: 6)
        .animation(.easeOut(duration: 0.2), value: fraction)
    }
}
