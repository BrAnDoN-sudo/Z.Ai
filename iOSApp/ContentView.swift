import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: LocalAIStore
    @FocusState private var isPromptFocused: Bool
    @State private var showDeleteConfirm: Bool = false
    @State private var promptInput: String = ""
    @State private var showSettings: Bool = false
    @State private var showModelPicker: Bool = false
    @State private var showThreadPicker: Bool = false

    struct MarkdownMessageText: View {
        let text: String

        private enum Block: Identifiable {
            case heading(level: Int, text: String)
            case bullet(text: String)
            case ordered(number: String, text: String)
            case code(language: String, code: String)
            case paragraph(text: String)

            var id: String {
                switch self {
                case .heading(let level, let text):
                    return "h\(level)-\(text.hashValue)"
                case .bullet(let text):
                    return "b-\(text.hashValue)"
                case .ordered(let number, let text):
                    return "o-\(number)-\(text.hashValue)"
                case .code(let language, let code):
                    return "c-\(language)-\(code.hashValue)"
                case .paragraph(let text):
                    return "p-\(text.hashValue)"
                }
            }
        }

        private var blocks: [Block] {
            let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            let lines = normalized.components(separatedBy: "\n")
            var result: [Block] = []
            var inCodeFence = false
            var codeLang = ""
            var codeLines: [String] = []

            for rawLine in lines {
                let trimmedLeading = rawLine.drop(while: { $0 == " " || $0 == "\t" })
                if trimmedLeading.hasPrefix("```") {
                    if !inCodeFence {
                        inCodeFence = true
                        codeLang = String(trimmedLeading.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                        codeLines = []
                    } else {
                        result.append(.code(language: codeLang, code: codeLines.joined(separator: "\n")))
                        inCodeFence = false
                        codeLang = ""
                        codeLines = []
                    }
                    continue
                }

                if inCodeFence {
                    codeLines.append(rawLine)
                    continue
                }

                let line = String(trimmedLeading)
                if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    continue
                }

                if line.hasPrefix("### ") {
                    result.append(.heading(level: 3, text: String(line.dropFirst(4))))
                } else if line.hasPrefix("## ") {
                    result.append(.heading(level: 2, text: String(line.dropFirst(3))))
                } else if line.hasPrefix("# ") {
                    result.append(.heading(level: 1, text: String(line.dropFirst(2))))
                } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                    result.append(.bullet(text: String(line.dropFirst(2))))
                } else if let dotRange = line.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
                    let prefix = String(line[..<dotRange.upperBound]).trimmingCharacters(in: .whitespaces)
                    let itemText = String(line[dotRange.upperBound...])
                    result.append(.ordered(number: prefix, text: itemText))
                } else {
                    result.append(.paragraph(text: line))
                }
            }

            if inCodeFence {
                result.append(.code(language: codeLang, code: codeLines.joined(separator: "\n")))
            }

            return result
        }

        private func inlineAttributed(_ raw: String) -> AttributedString {
            let options = AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
            return (try? AttributedString(markdown: raw, options: options)) ?? AttributedString(raw)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(blocks) { block in
                    switch block {
                    case .heading(let level, let content):
                        Text(inlineAttributed(content))
                            .font(level == 1 ? .title3.bold() : (level == 2 ? .headline.bold() : .subheadline.bold()))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)

                    case .bullet(let content):
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .font(.callout.weight(.semibold))
                            Text(inlineAttributed(content))
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.leading, 4)
                        .textSelection(.enabled)

                    case .ordered(let number, let content):
                        HStack(alignment: .top, spacing: 6) {
                            Text(number)
                                .font(.callout.monospacedDigit())
                            Text(inlineAttributed(content))
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.leading, 4)
                        .textSelection(.enabled)

                    case .code(let language, let code):
                        VStack(alignment: .leading, spacing: 4) {
                            if !language.isEmpty {
                                Text(language)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                Text(code)
                                    .font(.caption.monospaced())
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                        .textSelection(.enabled)

                    case .paragraph(let content):
                        Text(inlineAttributed(content))
                            .font(.callout)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    struct ThreadPickerSheet: View {
    @EnvironmentObject private var store: LocalAIStore
    @Environment(\.dismiss) private var dismiss

    let defaultModelFileName: String

    @State private var renamingThread: ChatThread?
    @State private var draftTitle: String = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.threads) { thread in
                    Button {
                        store.selectThread(thread)
                        dismiss()
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(thread.title.isEmpty ? "New Chat" : thread.title)
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                HStack(spacing: 8) {
                                    Text("\(thread.messages.count) msgs")
                                    if !thread.modelFileName.isEmpty {
                                        Text("• \(thread.modelFileName)")
                                            .lineLimit(1)
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if thread.id == store.activeThread.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .contextMenu {
                        Button {
                            draftTitle = thread.title
                            renamingThread = thread
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            draftTitle = thread.title
                            renamingThread = thread
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                }
            }
            .navigationTitle("Conversations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.createNewThread(defaultModelFileName: defaultModelFileName)
                        dismiss()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .alert("Rename Conversation", isPresented: Binding(
                get: { renamingThread != nil },
                set: { if !$0 { renamingThread = nil } }
            )) {
                TextField("Chat title", text: $draftTitle)
                Button("Save") {
                    if let target = renamingThread {
                        store.renameThread(target.id, to: draftTitle)
                    }
                    renamingThread = nil
                }
                Button("Cancel", role: .cancel) {
                    renamingThread = nil
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Z.Ai")
                        .font(.title.bold())
                    Spacer()

                    Button {
                        isPromptFocused = false
                        showThreadPicker = true
                    } label: {
                        Label("Chats", systemImage: "bubble.left.and.bubble.right")
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                    .disabled(store.isGenerating)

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
            .sheet(isPresented: $showThreadPicker) {
                ThreadPickerSheet(defaultModelFileName: settings.modelFileName)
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