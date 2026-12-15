import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: LocalAIStore
    @Environment(\.dismiss) private var dismiss
    @State private var showModelPicker: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Model") {
                    Button {
                        showModelPicker = true
                    } label: {
                        HStack {
                            Text("GGUF File")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(settings.modelFileName.isEmpty ? "None selected" : settings.modelFileName)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .disabled(store.isGenerating)
                }

                Section("Behavior & Sampling") {
                    TextField("System Prompt", text: $settings.systemPrompt, axis: .vertical)
                        .lineLimit(2...6)

                    VStack(alignment: .leading) {
                        Text("Temperature: \(settings.temperature, specifier: "%.2f")")
                        Slider(value: $settings.temperature, in: 0.0...2.0)
                    }

                    VStack(alignment: .leading) {
                        Text("Top P: \(settings.topP, specifier: "%.2f")")
                        Slider(value: $settings.topP, in: 0.0...1.0)
                    }

                    Stepper("Max Tokens: \(settings.maxTokens)", value: $settings.maxTokens, in: 16...8192, step: 64)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        store.bindSelectedModel(filename: settings.modelFileName, settings: settings)
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showModelPicker) {
                ModelPickerView(
                    selectedFileName: $settings.modelFileName,
                    isGenerating: store.isGenerating
                ) { chosenModel in
                    store.bindSelectedModel(filename: chosenModel.fileName, settings: settings)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}