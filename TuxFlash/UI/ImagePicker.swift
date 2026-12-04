import SwiftUI
import UniformTypeIdentifiers

struct ImagePicker: View {
    @EnvironmentObject private var state: AppState
    private let importing = State(initialValue: false)

    static let allowedTypes: [UTType] = [
        UTType(filenameExtension: "iso"),
        UTType(filenameExtension: "img"),
    ].compactMap { $0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FormRow("Образ") {
                HStack(spacing: 8) {
                    ImageField(image: state.image) { importing.wrappedValue = true }
                        .disabled(state.isRunning)
                    Button("Вибрати…") { importing.wrappedValue = true }
                        .disabled(state.isRunning)
                        .hoverLift()
                }
            }
            if let image = state.image {
                FormRow("") {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary(image))
                            .foregroundStyle(.secondary)
                        if let reason = image.report.blockingReason {
                            Label(reason, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                        } else if let warning = image.report.warning {
                            Label(warning, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            FormRow("SHA-256") {
                HStack(spacing: 8) {
                    TextField("необов'язково", text: $state.expectedSHA256)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.callout, design: .monospaced))
                        .disabled(state.isRunning)
                        .help("Вставте SHA-256 із сайту дистрибутива (можна весь рядок із SHA256SUMS)")
                    Button("Порахувати") { state.computeChecksum() }
                        .disabled(!state.canComputeChecksum)
                        .hoverLift()
                        .help("Обчислити SHA-256 файлу образу")
                }
            }
            if let line = checksumLine {
                FormRow("") {
                    HStack(spacing: 4) {
                        Label(line.text, systemImage: line.symbol)
                            .foregroundStyle(line.color)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let hash = state.computedSHA256 {
                            CopyButton(text: { hash }, help: L("Скопіювати обчислений SHA-256"))
                        }
                    }
                    .font(.caption)
                }
            }
        }
        .animation(LayoutAnimation.swiftUI, value: state.image)
        .fileImporter(isPresented: importing.projectedValue, allowedContentTypes: Self.allowedTypes) { result in
            if case .success(let url) = result {
                state.selectImage(at: url)
            }
        }
    }

    private func summary(_ image: AppState.SelectedImage) -> String {
        var parts = [ByteFormat.size(image.sizeBytes), image.report.typeDescription]
        if let label = image.report.volumeLabel { parts.append(L("мітка «%@»", label)) }
        return parts.joined(separator: " · ")
    }

    private var checksumLine: (text: String, symbol: String, color: Color)? {
        switch state.checksumStatus {
        case .match: return (L("SHA-256 збігається"), "checkmark.seal.fill", .green)
        case .mismatch: return (L("SHA-256 не збігається: %@", state.computedSHA256 ?? ""), "xmark.seal.fill", .red)
        case .invalid: return (L("Потрібно 64 шістнадцяткові символи"), "exclamationmark.triangle.fill", .red)
        case .notComputed: return (L("Перевіриться під час запису або натисніть «Порахувати»"), "clock", .secondary)
        case .empty:
            guard let hash = state.computedSHA256 else { return nil }
            return ("SHA-256: \(hash)", "number", .secondary)
        }
    }
}

/// The image "field": the whole box is a click target that opens the file chooser,
/// and it says that a file can also be dropped onto the window.
private struct ImageField: View {
    let image: AppState.SelectedImage?
    let choose: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 6) {
                Image(systemName: image == nil ? "arrow.down.doc" : "opticaldisc")
                    .foregroundStyle(image == nil ? Color.secondary : Color.accentColor)
                    .frame(width: 16)
                Text(image?.fileName ?? L("Перетягніть образ сюди"))
                    .foregroundStyle(image == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(nsColor: .separatorColor)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverLift()
        .opacity(isEnabled ? 1 : 0.6)
        .help(image?.url.path ?? L("Натисніть, щоб обрати образ (.iso, .img), або перетягніть файл на вікно"))
    }
}
