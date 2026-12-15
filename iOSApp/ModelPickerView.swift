import SwiftUI

struct DiscoveredGGUFModel: Identifiable, Hashable {
    let id: String
    let fileName: String
    let fileURL: URL
    let fileSizeBytes: Int64

    var formattedSize: String {
        let mb = Double(fileSizeBytes) / (1024 * 1024)
        if mb >= 1024 {
            return String(format: "%.2f GB", mb / 1024)
        }
        return String(format: "%.0f MB", mb)
    }
}

enum ModelFileScanner {
    static func scanDocumentsForGGUF() -> [DiscoveredGGUFModel] {
        let fm = FileManager.default
        guard let docsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return []
        }

        let urls = (try? fm.contentsOfDirectory(
            at: docsURL,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        return urls.compactMap { url in
            guard url.pathExtension.lowercased() == "gguf" else { return nil }
            let name = url.lastPathComponent
            if name.hasPrefix("._") { return nil }

            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { return nil }
            let size = Int64(values?.fileSize ?? 0)
            guard size > 0 else { return nil }

            return DiscoveredGGUFModel(
                id: name,
                fileName: name,
                fileURL: url,
                fileSizeBytes: size
            )
        }
        .sorted { $0.fileName.localizedCaseInsensitiveCompare($1.fileName) == .orderedAscending }
    }
}

struct ModelPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedFileName: String
    let isGenerating: Bool
    let onSelect: (DiscoveredGGUFModel) -> Void

    @State private var models: [DiscoveredGGUFModel] = []

    var body: some View {
        NavigationStack {
            Group {
                if models.isEmpty {
                    VStack(spacing: 10) {
                        Text("No .gguf models found")
                            .font(.callout.weight(.semibold))
                        Text("Add a .gguf file to the Z.Ai folder in the Files app, then tap Refresh.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    List(models) { model in
                        Button {
                            selectedFileName = model.fileName
                            onSelect(model)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.fileName)
                                        .font(.callout)
                                        .foregroundStyle(.primary)
                                    Text(model.formattedSize)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if model.fileName == selectedFileName {
                                    Image(systemName: "checkmark")
                                        .font(.callout.weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .disabled(isGenerating)
                    }
                }
            }
            .navigationTitle("Select Model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Refresh") {
                        models = ModelFileScanner.scanDocumentsForGGUF()
                    }
                    .font(.callout)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.callout)
                }
            }
            .onAppear {
                models = ModelFileScanner.scanDocumentsForGGUF()
            }
        }
        .preferredColorScheme(.dark)
    }
}