import Foundation
import Combine

@MainActor
final class LocalAIStore: ObservableObject {
    @Published var persistenceNote: String = ""
    @Published var threads: [ChatThread] = []
    @Published var activeThread: ChatThread = ChatThread()
    @Published var statusText: String = "No .gguf selected"
    @Published var boundModel: ValidatedModelFile? = nil
    @Published var outputText: String = "Ready for model binding."
    @Published var isGenerating: Bool = false

    private let engine = LocalInferenceEngine()
    private var generationTask: Task<Void, Never>?

    init() {}

    func createNewThread(defaultModelFileName: String) {
        cancelGeneration()
        persistHistory()

        let modelName = boundModel?.filename ?? defaultModelFileName
        let newThread = ChatThread(modelFileName: modelName)
        activeThread = newThread
        outputText = ""
        threads.insert(newThread, at: 0)
        persistenceNote = ChatHistoryStore.saveThreadsWithStatus(threads)
    }

    func selectThread(_ thread: ChatThread) {
        guard thread.id != activeThread.id else { return }
        cancelGeneration()
        persistHistory()

        if let latest = threads.first(where: { $0.id == thread.id }) {
            activeThread = latest
        } else {
            activeThread = thread
        }
        outputText = activeThread.messages.last(where: { $0.role == .assistant })?.content ?? ""
    }

    func renameThread(_ threadID: UUID, to newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if activeThread.id == threadID {
            activeThread.title = trimmed
        }
        if let idx = threads.firstIndex(where: { $0.id == threadID }) {
            threads[idx].title = trimmed
        }
        persistenceNote = ChatHistoryStore.saveThreadsWithStatus(threads)
    }

    func restoreFromSettings(_ settings: AppSettings) {
        let trimmed = settings.modelFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            bindSelectedModel(filename: trimmed, settings: settings)
        } else if let firstModel = ModelFileScanner.scanDocumentsForGGUF().first {
            bindSelectedModel(filename: firstModel.fileName, settings: settings)
        }
    }

    func bindSelectedModel(filename: String, settings: AppSettings? = nil) {
        do {
            let validated = try ModelFileValidator.validate(filename: filename)
            boundModel = validated
            if let settings {
                settings.modelFileName = validated.filename
            }
            statusText = "\(validated.filename) • \(validated.formattedSize)"
            outputText = "Model bound: \(validated.filename) (GGUF v\(validated.ggufVersion))"
            Task {
                await engine.reset()
            }
        } catch {
            boundModel = nil
            statusText = error.localizedDescription
            outputText = "Ready for model binding."
        }
    }

    func runPrompt(_ prompt: String, settings: AppSettings) {
        let cleanedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedPrompt.isEmpty else { return }

        guard let model = boundModel else {
            outputText = "Select and bind a valid .gguf model in Settings first."
            return
        }

        cancelGeneration()
        isGenerating = true
        outputText = ""

        activeThread.modelFileName = model.filename
        if activeThread.title == "New Chat" {
            activeThread.title = String(cleanedPrompt.prefix(36))
        }

        // 1. Snapshot prior messages BEFORE adding the new user turn & placeholder assistant turn
        let priorHistory = activeThread.messages
        activeThread.messages.append(ChatMessage(role: .user, content: cleanedPrompt))
        let assistantIndex = activeThread.messages.count
        activeThread.messages.append(ChatMessage(role: .assistant, content: ""))

        let config = InferenceConfig(
            modelURL: model.url,
            contextSize: max(512, settings.contextLength),
            gpuLayers: max(0, settings.gpuLayers),
            maxTokens: max(1, settings.maxTokens),
            temperature: Float(settings.temperature),
            topP: Float(settings.topP),
            systemPrompt: settings.systemPrompt
        )

        generationTask = Task {
            defer {
                isGenerating = false
                persistHistory()
            }
            do {
                // 2. Pass priorHistory into streamResponse
                let stream = await engine.streamResponse(
                    prompt: cleanedPrompt,
                    history: priorHistory,
                    config: config
                )
                for try await chunk in stream {
                    if Task.isCancelled { break }
                    outputText += chunk
                    if activeThread.messages.indices.contains(assistantIndex) {
                        activeThread.messages[assistantIndex].content += chunk
                    }
                }
                persistHistory()
            } catch is CancellationError {
                // Cancelled by user or new prompt
            } catch {
                let message = "Error: \(error.localizedDescription)"
                outputText = message
                if activeThread.messages.indices.contains(assistantIndex) {
                    activeThread.messages[assistantIndex].content = message
                }
            }
        }
    }

    func loadPersistedHistory(defaultModelFileName: String) {
        let result = ChatHistoryStore.loadThreadsWithStatus()
        persistenceNote = result.status
        if let mostRecent = result.threads.max(by: { $0.updatedAt < $1.updatedAt }) {
            threads = result.threads
            activeThread = mostRecent
        } else {
            let initial = ChatThread(modelFileName: defaultModelFileName)
            threads = [initial]
            activeThread = initial
            persistHistory()
        }
    }

    func persistHistory() {
        activeThread.updatedAt = Date()
        if let idx = threads.firstIndex(where: { $0.id == activeThread.id }) {
            if activeThread.messages.isEmpty && !threads[idx].messages.isEmpty {
                return
            }
            threads[idx] = activeThread
        } else {
            threads.insert(activeThread, at: 0)
        }
        threads.sort { $0.updatedAt > $1.updatedAt }
        persistenceNote = ChatHistoryStore.saveThreadsWithStatus(threads)
    }

    func deleteCurrentConversation(defaultModelFileName: String) {
        cancelGeneration()
        let currentID = activeThread.id
        threads.removeAll { $0.id == currentID }

        if let nextThread = threads.first {
            activeThread = nextThread
            outputText = activeThread.messages.last(where: { $0.role == .assistant })?.content ?? ""
        } else {
            let modelName = boundModel?.filename ?? defaultModelFileName
            let freshThread = ChatThread(modelFileName: modelName)
            activeThread = freshThread
            threads = [freshThread]
            outputText = ""
        }

        persistenceNote = ChatHistoryStore.saveThreadsWithStatus(threads)
    }

    func clearCurrentChat(defaultModelFileName: String) {
        deleteCurrentConversation(defaultModelFileName: defaultModelFileName)
    }

    func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
    }
}