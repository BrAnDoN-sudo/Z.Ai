import Foundation
import Combine

@MainActor
final class LocalAIStore: ObservableObject {
    @Published var statusText: String = "No .gguf selected"
    @Published var boundModel: ValidatedModelFile? = nil
    @Published var outputText: String = "Ready for model binding."
    @Published var isGenerating: Bool = false

    private let engine = LocalInferenceEngine()
    private var generationTask: Task<Void, Never>?

    init() {}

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
            defer { isGenerating = false }
            do {
                let stream = await engine.streamResponse(prompt: cleanedPrompt, config: config)
                for try await chunk in stream {
                    if Task.isCancelled { break }
                    outputText += chunk
                }
            } catch is CancellationError {
                // Cancelled by user or new prompt
            } catch {
                outputText = "Error: \(error.localizedDescription)"
            }
        }
    }

    func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
    }
}