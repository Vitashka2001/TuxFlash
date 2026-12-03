import SwiftUI
import UniformTypeIdentifiers

struct ImagePicker: View {
    @EnvironmentObject private var state: AppState

    static let allowedTypes: [UTType] = [
        UTType(filenameExtension: "iso"),
        UTType(filenameExtension: "img"),
    ].compactMap { $0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FormRow("Образ") {
                HStack {
                    TextField("Файл .iso або .img", text: .constant(state.image?.fileName ?? ""))
                        .textFieldStyle(.roundedBorder)
                        .disabled(true)
                    Button("ВИБРАТИ") { state.isImportingImage = true }
                        .disabled(state.isRunning)
                }
            }
            if let image = state.image {
                FormRow("") {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(summary(image))
                            .foregroundStyle(.secondary)
                        if let reason = image.report.blockingReason {
                            Text(reason).foregroundStyle(.red)
                        } else if let warning = image.report.warning {
                            Text("⚠️ " + warning).foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            FormRow("SHA-256") {
                HStack {
                    TextField("необов'язково", text: $state.expectedSHA256)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .disabled(state.isRunning)
                    Button("Порахувати") { state.computeChecksum() }
                        .disabled(!state.canComputeChecksum)
                }
            }
            if let line = checksumLine {
                FormRow("") {
                    Text(line.text)
                        .font(.caption)
                        .foregroundStyle(line.color)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .fileImporter(isPresented: $state.isImportingImage, allowedContentTypes: Self.allowedTypes) { result in
            if case .success(let url) = result {
                state.selectImage(at: url)
            }
        }
    }

    private func summary(_ image: AppState.SelectedImage) -> String {
        var parts = [ByteFormat.size(image.sizeBytes), image.report.typeDescription]
        if let label = image.report.volumeLabel { parts.append("мітка «\(label)»") }
        return parts.joined(separator: " · ")
    }

    private var checksumLine: (text: String, color: Color)? {
        switch state.checksumStatus {
        case .match: return ("✓ SHA-256 збігається", .green)
        case .mismatch: return ("✗ SHA-256 не збігається: \(state.computedSHA256 ?? "")", .red)
        case .invalid: return ("Потрібно 64 шістнадцяткові символи", .red)
        case .notComputed: return ("Буде перевірено під час запису або натисніть «Порахувати»", .secondary)
        case .empty:
            guard let hash = state.computedSHA256 else { return nil }
            return ("SHA-256: \(hash)", .secondary)
        }
    }
}
