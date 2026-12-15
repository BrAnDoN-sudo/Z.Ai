import Foundation

struct InferenceConfig: Sendable {
    let modelURL: URL
    let contextSize: Int
    let gpuLayers: Int
    let maxTokens: Int
    let temperature: Float
    let topP: Float
    let systemPrompt: String
}