import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: LocalAIStore
    @State private var promptInput: String = ""
    @State private var showSettings: Bool = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Local AI")
                        .font(.largeTitle.bold())
                    Spacer()
                    Button("Settings") {
                        showSettings = true
                    }
                    .buttonStyle(.bordered)
                }

                Text(store.statusText)
                    .font(.subheadline)
                    .foregroundStyle(store.boundModel == nil ? .secondary : .primary)

                ScrollView {
                    Text(store.outputText.isEmpty ? " " : store.outputText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .font(.body)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(spacing: 12) {
                    TextField("Enter prompt...", text: $promptInput, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.roundedBorder)
                        .disabled(store.isGenerating)

                    HStack(spacing: 12) {
                        Button(store.isGenerating ? "Generating..." : "Run") {
                            let text = promptInput
                            promptInput = ""
                            store.runPrompt(text, settings: settings)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.boundModel == nil || store.isGenerating || promptInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if store.isGenerating {
                            Button("Stop", role: .destructive) {
                                store.cancelGeneration()
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
            .padding()
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(settings)
                    .environmentObject(store)
            }
        }
        .preferredColorScheme(.dark)
    }
}