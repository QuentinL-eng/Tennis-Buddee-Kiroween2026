import AgentKit
import AgentTools
import Foundation
import llama

/// LFM2.5 run inside the app by llama.cpp (CO-1). One model and one context, used one request at a time.
/// Each request starts from an empty KV cache: coach chats are short, so re-reading the prompt is cheap.
public actor LlamaRuntime: LocalModelRuntime {
    /// Owns the llama.cpp model and context and frees them when the runtime goes away. Only the actor touches it.
    private final class Handles: @unchecked Sendable {
        let model: OpaquePointer
        let ctx: OpaquePointer
        let vocab: OpaquePointer
        init(model: OpaquePointer, ctx: OpaquePointer) {
            self.model = model
            self.ctx = ctx
            vocab = llama_model_get_vocab(model)
        }
        deinit {
            llama_free(ctx)
            llama_model_free(model)
        }
    }

    public nonisolated let label = "On this device"
    private let h: Handles
    private var ctx: OpaquePointer { h.ctx }
    private var vocab: OpaquePointer { h.vocab }
    private let batchSize: Int32 = 512

    public init(modelPath: String, gpu: Bool = true) throws {
        llama_backend_init()
        var mp = llama_model_default_params()
        mp.n_gpu_layers = gpu ? 99 : 0
        guard let m = llama_model_load_from_file(modelPath, mp) else {
            throw RuntimeError("The coach model could not be loaded.")
        }
        var cp = llama_context_default_params()
        cp.n_ctx = CoachModelPin.context
        cp.n_batch = UInt32(batchSize)
        cp.n_ubatch = UInt32(batchSize)
        let threads = Int32(max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 1)))
        cp.n_threads = threads
        cp.n_threads_batch = threads
        guard let c = llama_init_from_model(m, cp) else {
            llama_model_free(m)
            throw RuntimeError("The coach could not start (not enough memory?).")
        }
        h = Handles(model: m, ctx: c)
    }

    public func complete(_ messages: [ChatMessage], toolsJSON: String?, maxTokens: Int) async throws -> String {
        let prompt = PromptFormat.render(messages, toolsJSON: toolsJSON)
        var tokens = tokenize(prompt)
        guard !tokens.isEmpty else { throw RuntimeError("Empty prompt.") }
        let room = Int(CoachModelPin.context) - maxTokens
        if tokens.count > room { tokens = Array(tokens.suffix(room)) }  // keep the newest turns

        llama_memory_clear(llama_get_memory(ctx), true)
        let sampler = makeSampler()
        defer { llama_sampler_free(sampler) }
        guard let batch = llama_batch_ext_init(ctx) else { throw RuntimeError("No batch.") }
        defer { llama_batch_ext_free(batch) }

        var pos: Int32 = 0
        // prompt, in chunks of the batch size; logits only for the last token
        var start = 0
        while start < tokens.count {
            let end = min(tokens.count, start + Int(batchSize))
            llama_batch_ext_clear(batch)
            for k in start..<end {
                let idx = llama_batch_ext_add_token(batch, 0, tokens[k])
                guard idx >= 0 else { throw RuntimeError("Batch full.") }
                var p = pos
                _ = llama_batch_ext_set_pos(batch, idx, &p)
                _ = llama_batch_ext_set_output_logits(batch, idx, k == tokens.count - 1)
                pos += 1
            }
            guard llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch) == 0 else {
                throw RuntimeError("The coach could not read the question.")
            }
            start = end
        }

        var out = ""
        var bytes: [CChar] = []
        for _ in 0..<maxTokens {
            try Task.checkCancellation()
            let tok = llama_sampler_sample(sampler, ctx, -1)
            if llama_vocab_is_eog(vocab, tok) { break }
            bytes += piece(tok)
            if let s = String(validating: bytes.map { UInt8(bitPattern: $0) }, as: UTF8.self) {
                out += s
                bytes.removeAll()
            }
            if out.contains(PromptFormat.end) { break }
            llama_batch_ext_clear(batch)
            let idx = llama_batch_ext_add_token(batch, 0, tok)
            var p = pos
            _ = llama_batch_ext_set_pos(batch, idx, &p)
            _ = llama_batch_ext_set_output_logits(batch, idx, true)
            pos += 1
            guard llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch) == 0 else { break }
        }
        if let r = out.range(of: PromptFormat.end) { out = String(out[..<r.lowerBound]) }
        return out
    }

    private func makeSampler() -> UnsafeMutablePointer<llama_sampler> {
        let chain = llama_sampler_chain_init(llama_sampler_chain_default_params())!
        llama_sampler_chain_add(chain, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 64,
                                                                    CoachModelPin.repeatPenalty, 0, 0))
        llama_sampler_chain_add(chain, llama_sampler_init_top_k(CoachModelPin.topK))
        llama_sampler_chain_add(chain, llama_sampler_init_temp(CoachModelPin.temperature))
        llama_sampler_chain_add(chain, llama_sampler_init_dist(42))  // fixed seed: the same question gets the same answer
        return chain
    }

    private func tokenize(_ text: String) -> [llama_token] {
        let utf8 = Array(text.utf8CString)
        let n = Int32(utf8.count - 1)
        var buf = [llama_token](repeating: 0, count: Int(n) + 8)
        // add_special false: the prompt already starts with <|startoftext|>; parse_special true for the chat tokens
        var got = llama_tokenize(vocab, utf8, n, &buf, Int32(buf.count), false, true)
        if got < 0 {
            buf = [llama_token](repeating: 0, count: Int(-got))
            got = llama_tokenize(vocab, utf8, n, &buf, Int32(buf.count), false, true)
        }
        return Array(buf.prefix(Int(max(0, got))))
    }

    /// Special tokens are rendered, so tool-call markers reach the parser.
    private func piece(_ tok: llama_token) -> [CChar] {
        var buf = [CChar](repeating: 0, count: 64)
        var n = llama_token_to_piece(vocab, tok, &buf, Int32(buf.count), 0, true)
        if n < 0 {
            buf = [CChar](repeating: 0, count: Int(-n))
            n = llama_token_to_piece(vocab, tok, &buf, Int32(buf.count), 0, true)
        }
        return Array(buf.prefix(Int(max(0, n))))
    }
}
