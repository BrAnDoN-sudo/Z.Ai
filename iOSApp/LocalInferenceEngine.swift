import Foundation

actor LocalInferenceEngine {
    private let bridge = LlamaBridge()
    private var loadedModelPath: String?
    private var loadedContextSize: Int?
    private var loadedGPULayers: Int?

    func ensureInitialized(config: InferenceConfig) throws {
        let needsReload =
            loadedModelPath != config.modelURL.path ||
            loadedContextSize != config.contextSize ||
            loadedGPULayers != config.gpuLayers

        if needsReload {
            try bridge.loadModelAndContext(config: config)
            loadedModelPath = config.modelURL.path
            loadedContextSize = config.contextSize
            loadedGPULayers = config.gpuLayers
        }
    }

    func streamResponse(prompt: String, config: InferenceConfig) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    try self.ensureInitialized(config: config)
                    try self.bridge.streamCompletion(prompt: prompt) { token in
                        if Task.isCancelled {
                            return
                        }
                        continuation.yield(token)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    func reset() {
        bridge.unload()
        loadedModelPath = nil
        loadedContextSize = nil
        loadedGPULayers = nil
    }
}