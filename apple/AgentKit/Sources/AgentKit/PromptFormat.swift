import AgentTools
import Foundation

/// One turn of a conversation with the model.
public struct ChatMessage: Equatable, Sendable {
    public enum Role: String, Sendable { case system, user, assistant, tool }
    public let role: Role
    public let content: String

    public init(_ role: Role, _ content: String) {
        self.role = role
        self.content = content
    }
}

/// LFM2.5's chat format, written out the way its chat template (chat_template.jinja in the model repo) renders it:
/// `<|startoftext|>`, then `<|im_start|>role\ncontent<|im_end|>\n` per message, tools listed at the end of the system
/// prompt as `List of tools: [ {json}, ... ]`, and tool calls as `<|tool_call_start|>[name(arg='v')]<|tool_call_end|>`.
public enum PromptFormat {
    public static let bos = "<|startoftext|>"
    public static let end = "<|im_end|>"
    public static let callStart = "<|tool_call_start|>"
    public static let callEnd = "<|tool_call_end|>"

    public static func render(_ messages: [ChatMessage], toolsJSON: String?) -> String {
        var out = bos
        var rest = messages[...]
        var system = ""
        if let first = rest.first, first.role == .system {
            system = first.content
            rest = rest.dropFirst()
        }
        if let toolsJSON, toolsJSON.count > 2 {
            // schemaJSON is a JSON array; the template joins tools with ", " inside "[...]".
            let inner = String(toolsJSON.dropFirst().dropLast()).replacingOccurrences(of: "},{\"name\"", with: "}, {\"name\"")
            system += (system.isEmpty ? "" : "\n") + "List of tools: [" + inner + "]"
        }
        if !system.isEmpty { out += "<|im_start|>system\n\(system)\(end)\n" }
        for m in rest { out += "<|im_start|>\(m.role.rawValue)\n\(m.content)\(end)\n" }
        out += "<|im_start|>assistant\n"
        return out
    }
}

/// Reads tool calls out of model text. Accepts the model's native form `[name(a='x', b="y")]` between the call
/// tokens (or bare, when a server strips special tokens) and a JSON form `{"name": ..., "arguments": {...}}`.
/// Only calls whose name and arguments match the generated schema are returned.
public enum ToolCallParser {
    public struct Parsed: Equatable, Sendable {
        public let calls: [ToolCall]
        /// Text outside any call.
        public let text: String
        /// A call was written but did not match the schema.
        public let rejected: Bool
    }

    public static func parse(_ raw: String) -> Parsed {
        var text = raw
        var body: String?
        if let s = raw.range(of: PromptFormat.callStart) {
            let after = raw[s.upperBound...]
            let e = after.range(of: PromptFormat.callEnd)?.lowerBound ?? after.endIndex
            body = String(after[..<e])
            text = String(raw[..<s.lowerBound]) + (e < after.endIndex ? String(after[after.index(e, offsetBy: PromptFormat.callEnd.count)...]) : "")
        } else {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("["), t.hasSuffix(")]") || t.hasSuffix(")]\n") { body = t; text = "" }
            if t.hasPrefix("{"), t.contains("\"name\"") { body = t; text = "" }
        }
        guard let body else { return Parsed(calls: [], text: raw.trimmingCharacters(in: .whitespacesAndNewlines), rejected: false) }
        let found = pythonic(body) ?? json(body)
        let calls = (found ?? []).compactMap { ToolCall(name: $0.0, arguments: $0.1) }
        return Parsed(calls: calls, text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                      rejected: calls.isEmpty || calls.count != (found?.count ?? 0))
    }

    /// `[a(x='1'), b()]`
    static func pythonic(_ s: String) -> [(String, [String: String])]? {
        var t = Substring(s.trimmingCharacters(in: .whitespacesAndNewlines))
        guard t.first == "[", t.last == "]" else { return nil }
        t = t.dropFirst().dropLast()
        var out: [(String, [String: String])] = []
        var i = t.startIndex
        func skip() { while i < t.endIndex, t[i] == " " || t[i] == "," || t[i] == "\n" { i = t.index(after: i) } }
        func ident() -> String {
            let start = i
            while i < t.endIndex, t[i].isLetter || t[i].isNumber || t[i] == "_" { i = t.index(after: i) }
            return String(t[start..<i])
        }
        while true {
            skip()
            if i >= t.endIndex { break }
            let name = ident()
            guard !name.isEmpty, i < t.endIndex, t[i] == "(" else { return nil }
            i = t.index(after: i)
            var args: [String: String] = [:]
            while true {
                skip()
                guard i < t.endIndex else { return nil }
                if t[i] == ")" { i = t.index(after: i); break }
                let key = ident()
                skip()
                guard !key.isEmpty, i < t.endIndex, t[i] == "=" else { return nil }
                i = t.index(after: i)
                skip()
                guard i < t.endIndex else { return nil }
                let q = t[i]
                if q == "'" || q == "\"" {
                    i = t.index(after: i)
                    var v = ""
                    while i < t.endIndex, t[i] != q {
                        if t[i] == "\\", t.index(after: i) < t.endIndex { i = t.index(after: i) }
                        v.append(t[i])
                        i = t.index(after: i)
                    }
                    guard i < t.endIndex else { return nil }
                    i = t.index(after: i)
                    args[key] = v
                } else {
                    let start = i
                    while i < t.endIndex, t[i] != ",", t[i] != ")" { i = t.index(after: i) }
                    args[key] = t[start..<i].trimmingCharacters(in: .whitespaces)
                }
            }
            out.append((name, args))
        }
        return out
    }

    /// `{"name": "a", "arguments": {"x": "1"}}` or a list of them.
    static func json(_ s: String) -> [(String, [String: String])]? {
        guard let data = s.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) else { return nil }
        let list = (obj as? [[String: Any]]) ?? (obj as? [String: Any]).map { [$0] } ?? []
        let calls: [(String, [String: String])] = list.compactMap { d in
            guard let name = d["name"] as? String else { return nil }
            let a = (d["arguments"] as? [String: Any]) ?? [:]
            return (name, a.mapValues { "\($0)" })
        }
        return calls.isEmpty ? nil : calls
    }
}
