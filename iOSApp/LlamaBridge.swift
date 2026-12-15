import Foundation

enum InferenceBridgeError: LocalizedError {
    case modelLoadFailed(String)
    case contextInitFailed
    case tokenizeFailed
    case decodeFailed

    var errorDescription: String? {
        switch self {
        case .modelLoadFailed(let path):
            return "Failed to load GGUF model at '\(path)'."
        case .contextInitFailed:
            return "Failed to initialize inference context."
        case .tokenizeFailed:
            return "Failed to tokenize prompt."
        case .decodeFailed:
            return "Failed during token decoding."
        }
    }
}

final class LlamaBridge {
    private var isLoaded: Bool = false
    private var activeConfig: InferenceConfig?

    deinit {
        unload()
    }

    func loadModelAndContext(config: InferenceConfig) throws {
        unload()

        // TODO (Step 2): Call llama_backend_init(), llama_model_load_from_file(config.modelURL.path, modelParams),
        // and llama_init_from_model(model, ctxParams) using config.contextSize and config.gpuLayers.
        guard FileManager.default.fileExists(atPath: config.modelURL.path) else {
            throw InferenceBridgeError.modelLoadFailed(config.modelURL.path)
        }

        activeConfig = config
        isLoaded = true
    }

    func streamCompletion(
        prompt: String,
        onToken: @escaping @Sendable (String) -> Void
    ) throws {
        guard isLoaded, let config = activeConfig else {
            throw InferenceBridgeError.contextInitFailed
        }

        // TODO (Step 3): Format config.systemPrompt + prompt into the model's chat template,
        // evaluate initial tokens, and loop up to `config.maxTokens` while checking
        // `Task.isCancelled`, emitting each decoded token string via `onToken(...)`.
        _ = prompt
        _ = config
        onToken("[Bridge stub ready — hook llama.cpp token loop here]")
    }

    func unload() {
        // TODO (Step 2): Free llama_context and llama_model pointers cleanly.
        isLoaded = false
        activeConfig = nil
    }
}