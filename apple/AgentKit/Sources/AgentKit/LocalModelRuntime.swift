import AgentTools
import Foundation

/// A language model that runs on this device or on a local server (CO-1). It only turns a prompt into text.
public protocol LocalModelRuntime: Sendable {
    /// Short label for the UI ("On this iPhone", "Local server").
    var label: String { get }
    /// Generates the assistant reply for `messages`, at most `maxTokens` long.
    func complete(_ messages: [ChatMessage], toolsJSON: String?, maxTokens: Int) async throws -> String
}

public struct RuntimeError: Error, Equatable, CustomStringConvertible, Sendable {
    public let description: String
    public init(_ d: String) { description = d }
}

/// Any OpenAI-compatible server the player runs themself (Lemonade, `llama-server`). The prompt is rendered in
/// LFM2.5's own format and sent to `/v1/completions`, so tool calls work the same as on the phone.
public struct ServerRuntime: LocalModelRuntime {
    public let baseURL: URL
    public let model: String
    public var label: String { "Local server" }

    public init(baseURL: URL, model: String = "LFM2.5-1.2B-Instruct") {
        self.baseURL = baseURL
        self.model = model
    }

    public func complete(_ messages: [ChatMessage], toolsJSON: String?, maxTokens: Int) async throws -> String {
        var req = URLRequest(url: baseURL.appendingPathComponent("v1/completions"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 120
        let body: [String: Any] = [
            "model": model, "prompt": PromptFormat.render(messages, toolsJSON: toolsJSON), "max_tokens": maxTokens,
            "temperature": Double(SamplingDefaults.temperature), "top_k": Int(SamplingDefaults.topK),
            "repeat_penalty": Double(SamplingDefaults.repeatPenalty), "stop": [PromptFormat.end],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]], let text = choices.first?["text"] as? String
        else { throw RuntimeError("The local server did not answer. Check its address in Settings > Coach.") }
        return text
    }
}

/// Sampling settings from the model card (ADR 0011), via the generated pin.
enum SamplingDefaults {
    static let temperature = CoachModelPin.temperature
    static let topK = CoachModelPin.topK
    static let repeatPenalty = CoachModelPin.repeatPenalty
}
