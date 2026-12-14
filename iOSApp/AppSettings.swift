import Foundation
import Combine

final class AppSettings: ObservableObject {
    private enum Keys {
        static let modelFileName = "model_file_name"
        static let contextLength = "context_length"
        static let gpuLayers = "gpu_layers"
        static let systemPrompt = "system_prompt"
        static let temperature = "temperature"
        static let topP = "top_p"
        static let maxTokens = "max_tokens"
    }

    private let defaults: UserDefaults

    @Published var modelFileName: String {
        didSet { defaults.set(modelFileName, forKey: Keys.modelFileName) }
    }
    @Published var contextLength: Int {
        didSet { defaults.set(contextLength, forKey: Keys.contextLength) }
    }
    @Published var gpuLayers: Int {
        didSet { defaults.set(gpuLayers, forKey: Keys.gpuLayers) }
    }
    @Published var systemPrompt: String {
        didSet { defaults.set(systemPrompt, forKey: Keys.systemPrompt) }
    }
    @Published var temperature: Double {
        didSet { defaults.set(temperature, forKey: Keys.temperature) }
    }
    @Published var topP: Double {
        didSet { defaults.set(topP, forKey: Keys.topP) }
    }
    @Published var maxTokens: Int {
        didSet { defaults.set(maxTokens, forKey: Keys.maxTokens) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.modelFileName = defaults.string(forKey: Keys.modelFileName) ?? ""
        let savedCtx = defaults.integer(forKey: Keys.contextLength)
        self.contextLength = savedCtx > 0 ? savedCtx : 4096
        self.gpuLayers = defaults.object(forKey: Keys.gpuLayers) as? Int ?? 99
        self.systemPrompt = defaults.string(forKey: Keys.systemPrompt)
            ?? "You are a helpful, direct local assistant."
        self.temperature = defaults.object(forKey: Keys.temperature) as? Double ?? 0.7
        self.topP = defaults.object(forKey: Keys.topP) as? Double ?? 0.9
        let savedMax = defaults.integer(forKey: Keys.maxTokens)
        self.maxTokens = savedMax > 0 ? savedMax : 1024
    }
}