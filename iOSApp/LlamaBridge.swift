import Foundation

enum LlamaBridgeError: LocalizedError {
    case backendInitFailed
    case modelLoadFailed(String)
    case contextInitFailed
    case tokenizationFailed
    case decodeFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .backendInitFailed:
            return "Failed to initialize llama backend."
        case .modelLoadFailed(let path):
            return "Failed to load GGUF model at \(path)."
        case .contextInitFailed:
            return "Failed to allocate llama context (check contextLength / device RAM)."
        case .tokenizationFailed:
            return "Failed to tokenize prompt."
        case .decodeFailed(let code):
            return "llama_decode failed with code \(code)."
        }
    }
}

final class LlamaBridge {
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var activeConfig: InferenceConfig?
    private static var backendInitialized = false

    deinit {
        unload()
    }

    func loadModelAndContext(config: InferenceConfig) throws {
        // In loadModelAndContext(config:):
        if let active = activeConfig,
           active.modelURL == config.modelURL,
           active.contextSize == config.contextSize,
           active.gpuLayers == config.gpuLayers,
           model != nil,
           context != nil {
            return
        }

        unload()

        if !Self.backendInitialized {
            llama_backend_init()
            Self.backendInitialized = true
        }

        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = Int32(config.gpuLayers)

        guard let loadedModel = llama_model_load_from_file(config.modelURL.path, modelParams) else {
            throw LlamaBridgeError.modelLoadFailed(config.modelURL.lastPathComponent)
        }

        var ctxParams = llama_context_default_params()
        let nCtx = UInt32(max(512, config.contextSize))
        ctxParams.n_batch = min(512, nCtx)
        let threadCount = max(1, min(6, ProcessInfo.processInfo.activeProcessorCount - 2))
        ctxParams.n_threads = Int32(threadCount)
        ctxParams.n_threads_batch = Int32(threadCount)

        guard let loadedContext = llama_init_from_model(loadedModel, ctxParams) else {
            llama_model_free(loadedModel)
            throw LlamaBridgeError.contextInitFailed
        }

        self.model = loadedModel
        self.context = loadedContext
        self.activeConfig = config
    }

    func unload() {
        if let ctx = context {
            llama_free(ctx)
            context = nil
        }
        if let mdl = model {
            llama_model_free(mdl)
            model = nil
        }
        activeConfig = nil
    }

    func generateStream(
        prompt: String,
        history: [ChatMessage] = [],
        config: InferenceConfig,
        onToken: @escaping (String) -> Void,
        isCancelled: @escaping () -> Bool
    ) throws {
        try loadModelAndContext(config: config)

        guard let model = self.model, let ctx = self.context else {
            throw LlamaBridgeError.contextInitFailed
        }

        guard let vocab = llama_model_get_vocab(model) else {
            throw LlamaBridgeError.tokenizationFailed
        }

        // Clear KV cache so each run starts clean within n_ctx
        let memory = llama_get_memory(ctx)
        llama_memory_clear(memory, true)

        let nCtx = Int(llama_n_ctx(ctx))
        let trimmedHistory = trimHistoryToFit(
            history: history,
            systemPrompt: config.systemPrompt,
            newUserPrompt: prompt,
            nCtx: nCtx,
            maxNewTokens: config.maxTokens,
            vocab: vocab
        )

        let formattedPrompt = formatChatMLWithHistory(
            systemPrompt: config.systemPrompt,
            history: trimmedHistory,
            userPrompt: prompt
        )
        let promptTokens = try tokenize(text: formattedPrompt, vocab: vocab, addSpecial: true, parseSpecial: true)

        guard promptTokens.count < nCtx - 16 else {
            throw LlamaBridgeError.contextInitFailed
        }

        // Evaluate prompt tokens in chunks up to n_batch
        let batchSize = 512
        var batch = llama_batch_init(Int32(batchSize), 0, 1)
        defer { llama_batch_free(batch) }

        var offset = 0
        while offset < promptTokens.count {
            if isCancelled() { return }

            let chunkCount = min(batchSize, promptTokens.count - offset)
            batch.n_tokens = Int32(chunkCount)

            for i in 0..<chunkCount {
                let pos = Int32(offset + i)
                batch.token[i] = promptTokens[offset + i]
                batch.pos[i] = pos
                batch.n_seq_id[i] = 1
                if let seqIds = batch.seq_id[i] {
                    seqIds[0] = 0
                }
                batch.logits[i] = (offset + i == promptTokens.count - 1) ? 1 : 0
            }

            let status = llama_decode(ctx, batch)
            if status != 0 {
                throw LlamaBridgeError.decodeFailed(status)
            }
            offset += chunkCount
        }

        // Configure sampler chain (Top-P + Temperature + Dist)
        let chainParams = llama_sampler_chain_default_params()
        guard let sampler = llama_sampler_chain_init(chainParams) else {
            throw LlamaBridgeError.contextInitFailed
        }
        defer { llama_sampler_free(sampler) }

        llama_sampler_chain_add(sampler, llama_sampler_init_top_p(Float(config.topP), 1))
        if config.temperature <= 0.01 {
            llama_sampler_chain_add(sampler, llama_sampler_init_greedy())
        } else {
            llama_sampler_chain_add(sampler, llama_sampler_init_temp(Float(config.temperature)))
            llama_sampler_chain_add(sampler, llama_sampler_init_dist(UInt32.random(in: 0...UInt32.max)))
        }

        var currentPos = Int32(promptTokens.count)
        let maxNewTokens = min(config.maxTokens, nCtx - promptTokens.count)
        var utf8Buffer: [UInt8] = []

        for _ in 0..<maxNewTokens {
            if isCancelled() { break }

            let nextToken = llama_sampler_sample(sampler, ctx, -1)
            if llama_vocab_is_eog(vocab, nextToken) {
                break
            }

            let pieceBytes = tokenToBytes(token: nextToken, vocab: vocab)
            utf8Buffer.append(contentsOf: pieceBytes)

            // Flush valid UTF-8 characters cleanly without splitting multi-byte emojis/symbols
            if let decoded = String(bytes: utf8Buffer, encoding: .utf8) {
                if !decoded.isEmpty {
                    onToken(decoded)
                }
                utf8Buffer.removeAll(keepingCapacity: true)
            }

            batch.n_tokens = 1
            batch.token[0] = nextToken
            batch.pos[0] = currentPos
            batch.n_seq_id[0] = 1
            if let seqIds = batch.seq_id[0] {
                seqIds[0] = 0
            }
            batch.logits[0] = 1

            let decodeStatus = llama_decode(ctx, batch)
            if decodeStatus != 0 {
                throw LlamaBridgeError.decodeFailed(decodeStatus)
            }
            currentPos += 1
        }
    }

    func streamCompletion(
        prompt: String,
        history: [ChatMessage] = [],
        config: InferenceConfig,
        onToken: @escaping (String) -> Void,
        isCancelled: @escaping () -> Bool = { false }
    ) throws {
        try generateStream(
            prompt: prompt,
            history: history,
            config: config,
            onToken: onToken,
            isCancelled: isCancelled
        )
    }

    private func formatChatMLWithHistory(
        systemPrompt: String,
        history: [ChatMessage],
        userPrompt: String
    ) -> String {
        var out = ""
        let sys = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sys.isEmpty {
            out += "<|im_start|>system\n\(sys)<|im_end|>\n"
        }

        for msg in history {
            let text = msg.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            switch msg.role {
            case .system:
                if sys.isEmpty {
                    out += "<|im_start|>system\n\(text)<|im_end|>\n"
                }
            case .user:
                out += "<|im_start|>user\n\(text)<|im_end|>\n"
            case .assistant:
                out += "<|im_start|>assistant\n\(text)<|im_end|>\n"
            }
        }

        let usr = userPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        out += "<|im_start|>user\n\(usr)<|im_end|>\n<|im_start|>assistant\n"
        return out
    }

    private func trimHistoryToFit(
        history: [ChatMessage],
        systemPrompt: String,
        newUserPrompt: String,
        nCtx: Int,
        maxNewTokens: Int,
        vocab: OpaquePointer
    ) -> [ChatMessage] {
        // Reserve room for generation + safety margin so prompt evaluation doesn't fail n_ctx
        let tokenBudget = max(256, nCtx - maxNewTokens - 32)
        var kept = history.filter { msg in
            (msg.role == .user || msg.role == .assistant) &&
            !msg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        while !kept.isEmpty {
            let candidate = formatChatMLWithHistory(
                systemPrompt: systemPrompt,
                history: kept,
                userPrompt: newUserPrompt
            )
            if let tokens = try? tokenize(text: candidate, vocab: vocab, addSpecial: true, parseSpecial: true),
               tokens.count <= tokenBudget {
                break
            }
            // Drop oldest turn so newest context and current prompt stay intact
            kept.removeFirst()
        }

        return kept
    }

    private func tokenize(
        text: String,
        vocab: OpaquePointer,
        addSpecial: Bool,
        parseSpecial: Bool
    ) throws -> [llama_token] {
        let utf8Count = text.utf8.count
        let maxTokens = utf8Count + 16
        var tokens = [llama_token](repeating: 0, count: maxTokens)

        let count = text.withCString { cStr in
            llama_tokenize(
                vocab,
                cStr,
                Int32(utf8Count),
                &tokens,
                Int32(maxTokens),
                addSpecial,
                parseSpecial
            )
        }

        if count < 0 {
            let needed = Int(-count)
            tokens = [llama_token](repeating: 0, count: needed)
            let retry = text.withCString { cStr in
                llama_tokenize(
                    vocab,
                    cStr,
                    Int32(utf8Count),
                    &tokens,
                    Int32(needed),
                    addSpecial,
                    parseSpecial
                )
            }
            guard retry >= 0 else { throw LlamaBridgeError.tokenizationFailed }
            return Array(tokens.prefix(Int(retry)))
        }

        return Array(tokens.prefix(Int(count)))
    }

    private func tokenToBytes(token: llama_token, vocab: OpaquePointer) -> [UInt8] {
        var buffer = [CChar](repeating: 0, count: 128)
        let count = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        if count < 0 {
            let needed = Int(-count)
            buffer = [CChar](repeating: 0, count: needed)
            let retry = llama_token_to_piece(vocab, token, &buffer, Int32(needed), 0, false)
            guard retry > 0 else { return [] }
            return buffer.prefix(Int(retry)).map { UInt8(bitPattern: $0) }
        }
        guard count > 0 else { return [] }
        return buffer.prefix(Int(count)).map { UInt8(bitPattern: $0) }
    }
}