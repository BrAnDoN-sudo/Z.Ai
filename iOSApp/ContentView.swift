import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var showingSettings = false
    @State private var promptText = ""
    @State private var outputText = "Ready for model binding."

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text(settings.modelFileName.isEmpty ? "No .gguf selected" : settings.modelFileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView {
                    Text(outputText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }

                TextField("Enter prompt...", text: $promptText)
                    .textFieldStyle(.roundedBorder)

                Button("Run") {
                    outputText = "Prompt queued: \(promptText)"
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .navigationTitle("Local AI")
            .toolbar {
                Button("Settings") {
                    showingSettings = true
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
                    .environmentObject(settings)
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Model") {
                    TextField(".gguf filename in Documents", text: $settings.modelFileName)
                    Stepper("Context: \(settings.contextLength)", value: $settings.contextLength, in: 512...32768, step: 512)
                    Stepper("GPU Layers: \(settings.gpuLayers)", value: $settings.gpuLayers, in: 0...200)
                }
                Section("Behavior & Sampling") {
                    TextField("System Prompt", text: $settings.systemPrompt, axis: .vertical)
                    Slider(value: $settings.temperature, in: 0.0...2.0) {
                        Text("Temperature")
                    }
                    Slider(value: $settings.topP, in: 0.0...1.0) {
                        Text("Top-P")
                    }
                    Stepper("Max Tokens: \(settings.maxTokens)", value: $settings.maxTokens, in: 64...8192, step: 64)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                Button("Done") { dismiss() }
            }
        }
    }
}