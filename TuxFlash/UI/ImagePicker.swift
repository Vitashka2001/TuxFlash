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
                    Text("Розмір: \(ByteFormat.size(image.sizeBytes))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            FormRow("SHA-256") {
                HStack {
                    TextField("необов'язково", text: $state.expectedSHA256)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                    Button("Порахувати") {}
                        .disabled(true)
                        .help("З'явиться на етапі 4")
                }
            }
        }
        .fileImporter(isPresented: $state.isImportingImage, allowedContentTypes: Self.allowedTypes) { result in
            if case .success(let url) = result {
                state.selectImage(at: url)
            }
        }
    }
}
