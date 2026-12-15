import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: LocalAIStore
    @State private var promptInput: String = ""
    @State private var showSettings: Bool = false
    @State private var showModelPicker: Bool = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Z.Ai")
                        .font(.title.bold())
                    Spacer()
                    Button("Settings") {
                        showSettings = true
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                }

                Button {
                    showModelPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "cpu")
                            .font(.caption2)
                        Text(store.statusText)
                            .font(.caption)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.secondary.opacity(0.18), in: Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(store.boundModel == nil ? .secondary : .primary)
                .disabled(store.isGenerating)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(store.activeThread.messages) { message in
                            if !message.content.isEmpty || message.role == .assistant {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(message.role == .user ? "You" : "Z.Ai")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Text(message.content.isEmpty ? "…" : message.content)
                                        .font(.callout)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                }
                                .padding(10)
                                .background(
                                    message.role == .user
                                        ? Color.accentColor.opacity(0.16)
                                        : Color.secondary.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !store.persistenceNote.isEmpty {
                    Text(store.persistenceNote)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 10) {
                    TextField("Enter prompt...", text: $promptInput, axis: .vertical)
                        .font(.callout)
                        .lineLimit(1...4)
                        .textFieldStyle(.roundedBorder)
                        .disabled(store.isGenerating)

                    HStack(spacing: 10) {
                        Button {
                            let text = promptInput
                            promptInput = ""
                            store.runPrompt(text, settings: settings)
                        } label: {
                            Text(store.isGenerating ? "Generating..." : "Run")
                                .font(.callout.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.boundModel == nil || store.isGenerating || promptInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if store.isGenerating {
                            Button("Stop", role: .destructive) {
                                store.cancelGeneration()
                            }
                            .font(.callout)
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