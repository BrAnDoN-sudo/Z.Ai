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

        let memory = llama_get_memory(ctx)
        llama_memory_clear(memory, true)

        let formattedPrompt = formatPromptForModel(
            model: model,
            systemPrompt: config.systemPrompt,
            history: history,
            userPrompt: prompt
        )
        let promptTokens = try tokenize(text: formattedPrompt, vocab: vocab, addSpecial: true, parseSpecial: true)

        let nCtx = Int(llama_n_ctx(ctx))
        guard promptTokens.count < nCtx - 16 else {
            throw LlamaBridgeError.contextInitFailed
        }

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
        var recentTail = ""

        // Common end-of-turn / role-boundary markers across ChatML, Llama 3, Gemma, Phi, and Mistral
        let stopMarkers = [
            "<|im_end|>",
            "<|im_start|>",
            "<|eot_id|>",
            "<|end_of_text|>",
            "<end_of_turn>",
            "<start_of_turn>",
            "<|end|>",
            "</s>"
        ]

        for _ in 0..<maxNewTokens {
            if isCancelled() { break }

            let nextToken = llama_sampler_sample(sampler, ctx, -1)
            if llama_vocab_is_eog(vocab, nextToken) {
                break
            }

            let pieceBytes = tokenToBytes(token: nextToken, vocab: vocab)
            utf8Buffer.append(contentsOf: pieceBytes)

            if let decoded = String(bytes: utf8Buffer, encoding: .utf8) {
                utf8Buffer.removeAll(keepingCapacity: true)
                if !decoded.isEmpty {
                    recentTail += decoded
                    if recentTail.count > 64 {
                        recentTail = String(recentTail.suffix(64))
                    }

                    if let matchedMarker = stopMarkers.first(where: { recentTail.hasSuffix($0) }) {
                        let cleanChunk = String(decoded.dropLast(min(decoded.count, matchedMarker.count)))
                        if !cleanChunk.isEmpty {
                            onToken(cleanChunk)
                        }
                        break
                    }

                    onToken(decoded)
                }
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

    // MARK: - Universal GGUF Chat Template Formatting

    private func formatPromptForModel(
        model: OpaquePointer,
        systemPrompt: String,
        history: [ChatMessage],
        userPrompt: String
    ) -> String {
        let sys = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let usr = userPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        var turns: [(role: String, content: String)] = []
        if !sys.isEmpty {
            turns.append(("system", sys))
        }
        for msg in history {
            let trimmed = msg.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            turns.append((msg.role == .user ? "user" : "assistant", trimmed))
        }
        turns.append(("user", usr))

        let templatePtr = llama_model_chat_template(model, nil)

        // 1. Try applying the GGUF's embedded chat template directly
        if let formatted = applyLlamaChatTemplate(templatePtr: templatePtr, turns: turns) {
            return formatted
        }

        // 2. Retry folding system prompt into the first user message (for Gemma / Mistral templates)
        if !sys.isEmpty {
            var foldedTurns: [(role: String, content: String)] = []
            var mergedSystem = false
            for turn in turns where turn.role != "system" {
                if !mergedSystem && turn.role == "user" {
                    foldedTurns.append(("user", "\(sys)\n\n\(turn.content)"))
                    mergedSystem = true
                } else {
                    foldedTurns.append(turn)
                }
            }
            if let formatted = applyLlamaChatTemplate(templatePtr: templatePtr, turns: foldedTurns) {
                return formatted
            }
        }

        // 3. Fallback to ChatML if the GGUF lacks metadata or uses an unsupported custom Jinja template
        return formatChatMLFallback(turns: turns)
    }

    private func applyLlamaChatTemplate(
        templatePtr: UnsafePointer<CChar>?,
        turns: [(role: String, content: String)]
    ) -> String? {
        guard let templatePtr, !turns.isEmpty else { return nil }

        var roleCStrs: [UnsafeMutablePointer<CChar>?] = []
        var contentCStrs: [UnsafeMutablePointer<CChar>?] = []
        var cMessages: [llama_chat_message] = []

        defer {
            for ptr in roleCStrs { if let ptr { free(ptr) } }
            for ptr in contentCStrs { if let ptr { free(ptr) } }
        }

        for turn in turns {
            let rPtr = strdup(turn.role)
            let cPtr = strdup(turn.content)
            roleCStrs.append(rPtr)
            contentCStrs.append(cPtr)
            cMessages.append(llama_chat_message(role: rPtr, content: cPtr))
        }

        let estimatedBytes = turns.reduce(256) { $0 + $1.content.utf8.count + 64 }
        var buffer = [CChar](repeating: 0, count: estimatedBytes)

        var required = cMessages.withUnsafeBufferPointer { msgBuf in
            llama_chat_apply_template(
                templatePtr,
                msgBuf.baseAddress,
                msgBuf.count,
                true,
                &buffer,
                Int32(buffer.count)
            )
        }

        if required < 0 {
            return nil
        }

        if Int(required) >= buffer.count {
            let newSize = Int(required) + 64
            buffer = [CChar](repeating: 0, count: newSize)
            required = cMessages.withUnsafeBufferPointer { msgBuf in
                llama_chat_apply_template(
                    templatePtr,
                    msgBuf.baseAddress,
                    msgBuf.count,
                    true,
                    &buffer,
                    Int32(buffer.count)
                )
            }
            guard required > 0, Int(required) < buffer.count else { return nil }
        }

        return String(cString: buffer)
    }

    private func formatChatMLFallback(turns: [(role: String, content: String)]) -> String {
        var out = ""
        for turn in turns {
            out += "<|im_start|>\(turn.role)\n\(turn.content)<|im_end|>\n"
        }
        out += "<|im_start|>assistant\n"
        return out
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