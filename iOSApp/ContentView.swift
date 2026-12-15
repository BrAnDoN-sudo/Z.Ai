import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: LocalAIStore
    @FocusState private var isPromptFocused: Bool
    @State private var showDeleteConfirm: Bool = false
    @State private var promptInput: String = ""
    @State private var showSettings: Bool = false
    @State private var showModelPicker: Bool = false

    struct MarkdownMessageText: View {
    let text: String

    private var normalizedMarkdown: String {
        // Preserve fenced code blocks (```), while turning single \n into \n\n
        // so single newlines from the model don't collapse into one run-on line.
        let parts = text.components(separatedBy: "```")
        return parts.enumerated().map { index, part in
            if index % 2 == 1 {
                return part
            }
            var s = part.replacingOccurrences(of: "\r\n", with: "\n")
            // Collapse 2+ newlines to a placeholder first so we don't double-inflate existing paragraphs
            s = s.replacingOccurrences(of: "\n\n+", with: "\u{0000}", options: .regularExpression)
            s = s.replacingOccurrences(of: "\n", with: "\n\n")
            s = s.replacingOccurrences(of: "\u{0000}", with: "\n\n")
            return s
        }.joined(separator: "```")
    }

    private var attributed: AttributedString? {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full
        )
        return try? AttributedString(markdown: normalizedMarkdown, options: options)
    }

    var body: some View {
        if let attributed {
            Text(attributed)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        } else {
            Text(text)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
    }
}

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Z.Ai")
                        .font(.title.bold())
                    Spacer()
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                    .disabled(store.isGenerating || store.activeThread.messages.isEmpty)

                    Button("Settings") {
                        isPromptFocused = false
                        showSettings = true
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                }
                .confirmationDialog(
                    "Delete current conversation?",
                    isPresented: $showDeleteConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Delete Conversation", role: .destructive) {
                        store.deleteCurrentConversation(defaultModelFileName: settings.modelFileName)
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This permanently removes the stored messages for this chat.")
                }

                Button {
                    isPromptFocused = false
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

                                    if message.content.isEmpty {
                                        Text("…")
                                            .font(.callout)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    } else {
                                        MarkdownMessageText(text: message.content)
                                    }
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
                .scrollDismissesKeyboard(.interactively)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !store.persistenceNote.isEmpty {
                    Text(store.persistenceNote)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 10) {
                    HStack(alignment: .bottom, spacing: 8) {
                        TextField("Enter prompt...", text: $promptInput, axis: .vertical)
                            .font(.callout)
                            .lineLimit(1...4)
                            .textFieldStyle(.roundedBorder)
                            .focused($isPromptFocused)
                            .disabled(store.isGenerating)

                        if isPromptFocused {
                            Button {
                                isPromptFocused = false
                            } label: {
                                Image(systemName: "keyboard.chevron.compact.down")
                                    .font(.callout)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Dismiss Keyboard")
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            let text = promptInput
                            promptInput = ""
                            isPromptFocused = false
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