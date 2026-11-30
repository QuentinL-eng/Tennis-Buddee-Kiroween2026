import AgentTools
import Foundation

/// What a tool hands back: numbers already formatted by code (shown to the model only as `{name}`), plain words
/// the model may repeat, a card the app draws, and a code-written answer used when the model's text is refused.
public struct ToolResult: Sendable {
    public var numbers: [String: String]
    public var words: [String: String]
    public var card: CoachCard
    public var fallback: String

    public init(numbers: [String: String] = [:], words: [String: String] = [:], card: CoachCard = .none, fallback: String) {
        self.numbers = numbers
        self.words = words
        self.card = card
        self.fallback = fallback
    }

    /// The tool message the model reads: one labelled line per fact, numbers as `{placeholders}`, words as they
    /// are. Labels come from tools.yaml, so the model knows what each placeholder measures.
    func forModel(about: [String: String]) -> String {
        var lines: [String] = []
        for k in about.keys.sorted() {
            if numbers[k] != nil {
                lines.append("- \(about[k]!): {\(k)}")
            } else if let w = words[k] {
                lines.append("- \(about[k]!): \(w)")
            }
        }
        // sorted, so the same facts always make the same prompt (training chats must match what the phone sends)
        for k in words.keys.sorted() where about[k] == nil { lines.append("- \(k.replacingOccurrences(of: "_", with: " ")): \(words[k]!)") }
        return lines.isEmpty ? "No data yet." : lines.joined(separator: "\n")
    }

    var allFacts: [String: String] { numbers.merging(words) { a, _ in a } }
}

public enum CoachCard: Equatable, Sendable {
    case none
    case stats(title: String, rows: [Row])
    case drill(Drill)

    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String { label }
        public let label: String
        public let value: String
        public init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }
}

/// The app's side of the tools: reads its stores and answers each call (CO-3).
@MainActor
public protocol ToolExecutor: AnyObject {
    func run(_ call: ToolCall) -> ToolResult
}

public struct CoachReply: Equatable, Sendable {
    public let text: String
    public let cards: [CoachCard]
    public let calls: [ToolCall]
    /// How the reply was made, for the eval harness and the diagnostics line.
    public struct Trace: Equatable, Sendable {
        public var modelChoseTool = false
        public var routedByRules = false
        public var digitRejections = 0
        /// Answers refused for a tennis word above the player's level (CQ-3).
        public var termRejections = 0
        /// Answers refused for mixing or dropping measured/coached labels or tool facts (CV-7).
        public var labelRejections = 0
        public var usedFallbackText = false
        public var rawFirst = ""
        public var rawSecond = ""
    }
    public let trace: Trace
}

/// Ask -> the model picks a tool -> code runs it -> the model words the answer with placeholders -> code fills them.
@MainActor
public final class CoachEngine {
    public let runtime: any LocalModelRuntime
    private weak var tools: (any ToolExecutor)?

    static let systemPrompt = """
        You are the Tennis Buddee coach. You help a club tennis player improve, using data from their smart racket.
        Always call exactly one tool before you answer. Choose it by what the player asks:
        - how a stroke is going, where they hit the strings, or the sweet spot: stroke_lab
        - their last or latest shot: last_shot
        - a session or today's practice: session_summary
        - whether they are getting better or improving: compare_periods
        - a drill, practice or exercise: make_drill
        - what to work on, what they do wrong, tips or advice to improve: diagnose
        """

    /// The wording request, with an example made from the first number fact the tools actually returned. When the tool
    /// gave advice, the answer follows the three layers in order (CV-7): the issue, the exact change, what the data shows,
    /// the steps to try and any progress, with measured facts and coached steps kept apart.
    static func writePrompt(example: (about: String, key: String)?, advice: Bool) -> String {
        var p = advice ? """
            Now answer the player using only the facts above.
            Say the main issue first, then the target. If the facts show what the data measured, say it next, starting "Your data shows". Then give the steps to try, starting "Try this". If the facts show progress, say it last.
            Keep the steps as given: do not add or drop any.
            Write each number as its placeholder in curly braces, copied exactly.
            """ : """
            Now answer the player in two or three short, friendly sentences, using only the facts above.
            Do not say better, worse or improving unless a fact says so.
            Write each number as its placeholder in curly braces, copied exactly.
            """
        if let e = example { p += " For example: \"\(e.about) is {\(e.key)}\"." }
        p += advice ? " Never write digits or number words yourself." : " Never write digits or number words yourself. End with one clear thing to try."
        return p
    }

    public init(runtime: any LocalModelRuntime, tools: any ToolExecutor) {
        self.runtime = runtime
        self.tools = tools
    }

    /// The system prompt for one player: the fixed coach rules plus the voice and word list of their level (CQ-2).
    static func fullSystemPrompt(level: PlayerLevel) -> String {
        systemPrompt + "\n" + TermGuard.prompt(level: level)
    }

    public func ask(_ question: String, history: [ChatMessage] = [], level: PlayerLevel = .default) async throws -> CoachReply {
        var trace = CoachReply.Trace()
        var messages = [ChatMessage(.system, Self.fullSystemPrompt(level: level))] + history.suffix(4) + [ChatMessage(.user, question)]

        // 1. tool choice
        let first = try await runtime.complete(messages, toolsJSON: AgentTools.schemaJSON, maxTokens: 96)
        trace.rawFirst = first
        let parsed = ToolCallParser.parse(first)
        var calls = Array(parsed.calls.prefix(2))
        trace.modelChoseTool = !calls.isEmpty
        if calls.isEmpty {
            calls = [Self.route(question)]
            trace.routedByRules = true
        }

        // 2. run tools in code
        guard let tools else { throw RuntimeError("Coach tools are not ready.") }
        let results = calls.map { tools.run($0) }
        var facts: [String: String] = [:]
        for r in results { facts.merge(r.allFacts) { a, _ in a } }

        // 3. wording, checked by the number guard; one retry, then the code-written answer
        let callText = PromptFormat.callStart + "[" + calls.map(Self.render).joined(separator: ", ") + "]" + PromptFormat.callEnd
        messages.append(ChatMessage(.assistant, callText))
        for (c, r) in zip(calls, results) { messages.append(ChatMessage(.tool, r.forModel(about: c.factAbout))) }
        let example = zip(calls, results).lazy.compactMap { c, r -> (about: String, key: String)? in
            guard let k = c.facts.first(where: { r.numbers[$0] != nil }), let a = c.factAbout[k] else { return nil }
            return (a, k)
        }.first
        let gaveAdvice = results.contains { $0.words["advice"] != nil }
        messages.append(ChatMessage(.user, Self.writePrompt(example: example, advice: gaveAdvice)))
        var text: String?
        let pass2Limit = gaveAdvice ? 256 : 120
        for attempt in 0..<2 {
            let raw = try await runtime.complete(messages, toolsJSON: nil, maxTokens: pass2Limit)
            if attempt == 0 { trace.rawSecond = raw }
            let clean = ToolCallParser.parse(raw).text
            switch NumberGuard.fill(clean, facts: facts) {
            case .ok(let t) where !t.isEmpty:
                // the term and advice-label checks run on the model's own words, before code fills in numbers
                if case .tooTechnical(let term) = TermGuard.check(clean, level: level) {
                    trace.termRejections += 1
                    messages.append(ChatMessage(.assistant, clean))
                    messages.append(ChatMessage(.user, TermGuard.retryMessage(term)))
                } else {
                    let adviceVerdict = AdviceGuard.check(clean, results: results)
                    if adviceVerdict != .ok {
                        trace.labelRejections += 1
                        messages.append(ChatMessage(.assistant, clean))
                        messages.append(ChatMessage(.user, AdviceGuard.retryMessage(adviceVerdict)))
                    } else {
                        text = t
                    }
                }
            default:
                trace.digitRejections += 1
                messages.append(ChatMessage(.assistant, clean))
                messages.append(ChatMessage(.user, "Do not write any digits or number words. Use the {placeholders} only."))
            }
            if text != nil { break }
        }
        if text == nil { trace.usedFallbackText = true }
        let final = text ?? TermGuard.simplify(results.map(\.fallback).joined(separator: " "), level: level)
        return CoachReply(text: final, cards: results.map(\.card).filter { $0 != .none }, calls: calls, trace: trace)
    }

    /// The call as the model's own format writes it.
    static func render(_ c: ToolCall) -> String {
        switch c {
        case .strokeLab(let s): "stroke_lab(stroke='\(s.rawValue)')"
        case .lastShot: "last_shot()"
        case .sessionSummary: "session_summary()"
        case .comparePeriods(let s, let p): "compare_periods(stroke='\(s.rawValue)', period='\(p.rawValue)')"
        case .makeDrill(let f, let s): "make_drill(focus='\(f.rawValue)', stroke='\(s.rawValue)')"
        case .diagnose(let s): "diagnose(stroke='\(s.rawValue)')"
        }
    }

    /// Used only when the model wrote no valid call: a plain keyword match so the player still gets an answer.
    /// The trace marks it, and the eval harness counts it as a model miss.
    public static func route(_ q: String) -> ToolCall {
        let s = q.lowercased()
        let stroke: ToolStroke = s.contains("backhand") ? .backhand : s.contains("forehand") ? .forehand
            : s.contains("serve") ? .serve : s.contains("volley") ? .volley : .all
        if s.contains("drill") || s.contains("practi") {
            let focus: ToolFocus = s.contains("sweet") ? .sweetSpot : s.contains("late") || s.contains("tired") ? .lateFade
                : s.contains("topspin") ? .topspin : s.contains("slice") ? .slice : s.contains("serve") ? .serve
                : s.contains("tip") || s.contains("throat") || s.contains("middle") ? .contactHeight : .consistency
            return .makeDrill(focus: focus, stroke: stroke)
        }
        let words = Set(s.split { !$0.isLetter }.map(String.init))
        if s.contains("work on") || s.contains("advice") || !words.isDisjoint(with: ["wrong", "tip", "tips", "fix"]) {
            return .diagnose(stroke: stroke)
        }
        if s.contains("last shot") || s.contains("that shot") || s.contains("latest") { return .lastShot }
        if s.contains("session") || s.contains("today") { return .sessionSummary }
        if s.contains("better") || s.contains("improv") || s.contains("compare") || s.contains("week") || s.contains("month") {
            return .comparePeriods(stroke: stroke, period: s.contains("week") ? .week : .month)
        }
        return .strokeLab(stroke: stroke)
    }
}
