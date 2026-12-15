import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: LocalAIStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Model") {
                    TextField(".gguf filename in Documents", text: $settings.modelFileName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Stepper("Context: \(settings.contextLength)", value: $settings.contextLength, in: 512...32768, step: 512)
                    Stepper("GPU Layers: \(settings.gpuLayers)", value: $settings.gpuLayers, in: 0...128)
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
        }
        .preferredColorScheme(.dark)
    }
}