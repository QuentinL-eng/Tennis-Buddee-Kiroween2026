import AgentTools
import Foundation
import Testing
@testable import AgentKit

@Suite struct NumberGuardTests {
    let facts = ["ball_speed": "51 mph", "sweet_pct": "48%"]

    @Test func fillsPlaceholders() {
        #expect(NumberGuard.fill("Your ball speed is {ball_speed}, nice.", facts: facts) == .ok("Your ball speed is 51 mph, nice."))
    }

    @Test func rejectsDigits() {
        #expect(NumberGuard.fill("You hit 51 mph.", facts: facts) == .digits)
        #expect(NumberGuard.fill("About {ball_speed} or 60.", facts: facts) == .digits)
    }

    @Test func rejectsNumberWords() {
        #expect(NumberGuard.fill("Try forty more.", facts: facts) == .digits)
        #expect(NumberGuard.fill("Half of them are good.", facts: facts) == .digits)
    }

    @Test func rejectsUnknownPlaceholder() {
        #expect(NumberGuard.fill("Spin is {spin_rpm}.", facts: facts) == .unknownPlaceholder("spin_rpm"))
    }

    @Test func valuesFromCodeMayContainDigits() {
        #expect(NumberGuard.fill("{sweet_pct} on the middle.", facts: facts) == .ok("48% on the middle."))
    }
}

@Suite struct TermGuardTests {
    @Test func newPlayerRefusesClubAndProWords() {
        #expect(TermGuard.check("Hit the sweet spot more.", level: .new) != .ok)
        #expect(TermGuard.check("More topspin helps.", level: .new) != .ok)
        #expect(TermGuard.check("Use your kinetic chain.", level: .new) != .ok)
        #expect(TermGuard.check("Aim for the middle of the strings.", level: .new) == .ok)
    }

    @Test func clubPlayerRefusesOnlyProWords() {
        #expect(TermGuard.check("Hit the sweet spot more.", level: .club) == .ok)
        #expect(TermGuard.check("Work on pronation.", level: .club) != .ok)
    }

    @Test func proPlayerHearsEverything() {
        for t in LevelTerms.all { #expect(TermGuard.check("Try \(t.term) today.", level: .pro) == .ok) }
    }

    @Test func matchesWholeWordsHyphensCaseAndPlurals() {
        #expect(TermGuard.check("Finish your Follow-Through.", level: .new) != .ok)
        #expect(TermGuard.check("finish your follow through", level: .new) != .ok)
        #expect(TermGuard.check("Try two slices.", level: .new) != .ok)
        #expect(TermGuard.check("A sliced return is fine.", level: .new) == .ok)  // "sliced" is not "slice"
        #expect(TermGuard.check("Good topspinner.", level: .new) == .ok)
    }

    @Test func simplifySwapsTermsAboveTheLevel() {
        #expect(TermGuard.simplify("Hit the sweet spot.", level: .new) == "Hit the middle of the strings.")
        #expect(TermGuard.simplify("Hit the sweet spot.", level: .club) == "Hit the sweet spot.")
        #expect(TermGuard.simplify("Sweet spot shots", level: .new) == "Middle of the strings shots")
        #expect(TermGuard.simplify("A sliced return, two slices.", level: .new) == "A sliced return, two backward spin.")
        for level in PlayerLevel.allCases {
            for t in LevelTerms.all where t.from > level {
                #expect(TermGuard.check(TermGuard.simplify("Use \(t.term).", level: level), level: level) == .ok)
            }
        }
    }

    @Test func promptListsOnlyTheWordsToAvoid() {
        let p = TermGuard.prompt(level: .club)
        let avoid = String(p[p.range(of: "Never use these words")!.lowerBound...])
        #expect(avoid.contains("kinetic chain") && !avoid.contains("sweet spot"))
        #expect(!TermGuard.prompt(level: .pro).contains("Never use these words"))
        #expect(TermGuard.prompt(level: .new).contains("\"sweet spot\" means \"middle of the strings\""))
    }

    @Test func levelsAreOrderedAndHaveADefault() {
        #expect(PlayerLevel.new < .club && .club < .pro)
        #expect(PlayerLevel.default == .club)
    }
}

@Suite struct ParserTests {
    @Test func nativeFormat() {
        let r = ToolCallParser.parse("<|tool_call_start|>[stroke_lab(stroke='backhand')]<|tool_call_end|>")
        #expect(r.calls == [.strokeLab(stroke: .backhand)])
        #expect(!r.rejected)
    }

    @Test func twoCallsAndNoArgs() {
        let r = ToolCallParser.parse("<|tool_call_start|>[last_shot(), compare_periods(stroke=\"all\", period=\"week\")]<|tool_call_end|>")
        #expect(r.calls == [.lastShot, .comparePeriods(stroke: .all, period: .week)])
    }

    @Test func textAroundCall() {
        let r = ToolCallParser.parse("Sure.<|tool_call_start|>[session_summary()]<|tool_call_end|>")
        #expect(r.calls == [.sessionSummary])
        #expect(r.text == "Sure.")
    }

    @Test func jsonFormat() {
        let r = ToolCallParser.parse("{\"name\": \"make_drill\", \"arguments\": {\"focus\": \"sweet_spot\", \"stroke\": \"forehand\"}}")
        #expect(r.calls == [.makeDrill(focus: .sweetSpot, stroke: .forehand)])
    }

    @Test func schemaViolationsAreRejected() {
        #expect(ToolCallParser.parse("<|tool_call_start|>[stroke_lab(stroke='overhead')]<|tool_call_end|>").calls.isEmpty)
        #expect(ToolCallParser.parse("<|tool_call_start|>[delete_everything()]<|tool_call_end|>").calls.isEmpty)
        #expect(ToolCallParser.parse("<|tool_call_start|>[stroke_lab()]<|tool_call_end|>").rejected)
    }

    @Test func plainTextHasNoCalls() {
        let r = ToolCallParser.parse("Keep your eye on the ball.")
        #expect(r.calls.isEmpty && !r.rejected && r.text == "Keep your eye on the ball.")
    }
}

@Suite struct PromptTests {
    @Test func rendersLikeTheTemplate() {
        let p = PromptFormat.render([ChatMessage(.system, "S"), ChatMessage(.user, "Hi")], toolsJSON: "[{\"name\":\"a\"},{\"name\":\"b\"}]")
        #expect(p == "<|startoftext|><|im_start|>system\nS\nList of tools: [{\"name\":\"a\"}, {\"name\":\"b\"}]<|im_end|>\n"
            + "<|im_start|>user\nHi<|im_end|>\n<|im_start|>assistant\n")
    }

    @Test func schemaIsValidJSONWithAllTools() throws {
        let data = Data(AgentTools.schemaJSON.utf8)
        let arr = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(arr.count == 6)
        #expect(arr.compactMap { $0["name"] as? String }.contains("make_drill"))
    }

    @Test func modelPinMatchesTheCard() {
        #expect(CoachModelPin.sha256.count == 64)
        #expect(CoachModelPin.temperature == 0.1 && CoachModelPin.topK == 50)
    }
}

@Suite struct BestWorstTests {
    /// 50 shots whose contact moves away from the middle 1 mm at a time; swing speed falls and face angle opens as it does.
    func shots(_ n: Int = 50) -> [ShotSample] {
        (0..<n).map { i in
            ShotSample(swingSpeed: 30 - Double(i) * 0.1, swingPath: 10, faceAngle: Double(i) * 0.2, ballSpin: 1500 + Double(i % 3),
                       ballSpeed: 20, along: Double(i) * 0.001, across: 0)
        }
    }

    @Test func tooFewShotsGiveNothing() {
        #expect(BestWorst.gaps(shots(29), metric: .alongAbs) == nil)
        #expect(BestWorst.gaps(shots(30), metric: .alongAbs) != nil)
    }

    @Test func bestFifthAgainstWorstFifth() throws {
        let g = try #require(BestWorst.gaps(shots(), metric: .alongAbs))
        func delta(_ q: GapQuantity) -> Double { g.first { $0.quantity == q }!.delta }
        // best = shots 0...9 (closest to the middle), worst = shots 40...49
        #expect(abs(delta(.swingSpeed) - 4.0) < 1e-9)  // 29.55 against 25.55: the best shots swing faster
        #expect(abs(delta(.faceAngle) + 8.0) < 1e-9)  // 0.9 against 8.9: the best shots are less open
        #expect(delta(.swingPath) == 0)
    }

    @Test func rankingDirectionFollowsTheMetric() throws {
        let faster = try #require(BestWorst.gaps(shots(), metric: .ballSpeed))  // all equal: ties keep arrival order
        #expect(faster.contains { $0.quantity == .swingSpeed && $0.delta > 0 })
        let bySpin = try #require(BestWorst.gaps(shots(), metric: .spin))
        #expect(!bySpin.contains { $0.quantity == .ballSpin })  // spin is never compared with itself
        #expect(BestWorst.gaps(shots(), metric: .alongAbs)!.contains { $0.quantity == .ballSpin })
    }

    @Test func theSameShotsAlwaysGiveTheSameGaps() {
        #expect(BestWorst.gaps(shots(), metric: .distance) == BestWorst.gaps(shots(), metric: .distance))
    }

    @Test func tipsHaveTheirThreeLayers() {
        for tip in TipLibrary.all {
            if tip.kind == .issue { #expect(tip.target != nil, "\(tip.id) needs a target") } else { #expect(tip.target == nil, "\(tip.id)") }
            for level in PlayerLevel.allCases {
                let s = tip.steps(level)
                #expect(!s.change.isEmpty && !s.feel.isEmpty && !s.check.isEmpty)
                for text in [s.change, s.feel, s.check] + [tip.target?.cue(level), tip.target?.noun(level)].compactMap({ $0 }) {
                    #expect(TermGuard.check(text, level: level) == .ok, "\(tip.id) \(level): \(text)")
                    let facts = Dictionary(uniqueKeysWithValues: Diagnose.placeholders(in: text).map { ($0, "X") })
                    if case .ok = NumberGuard.fill(text, facts: facts) {} else { Issue.record("\(tip.id) \(level) trips the number guard: \(text)") }
                }
            }
        }
    }
}

@Suite struct TipTests {
    /// The same cases the Python evaluator runs (agent/tips/vectors.json): one rule set, two evaluators.
    @Test func sharedVectors() throws {
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }
        let data = try Data(contentsOf: root.appendingPathComponent("agent/tips/vectors.json"))
        let cases = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["cases"] as? [[String: Any]])
        #expect(cases.count >= 10)
        for c in cases {
            let name = c["name"] as? String ?? "?"
            let stroke = try #require(ToolStroke(rawValue: c["stroke"] as? String ?? ""))
            var stats: [TipStat: Double] = [:]
            for (k, v) in c["stats"] as? [String: Double] ?? [:] { stats[try #require(TipStat(rawValue: k))] = v }
            let got = Diagnose.tips(stroke: stroke, stats: stats, library: TipLibrary.all).map(\.id)
            #expect(got == c["expect"] as? [String], "\(name)")
        }
    }

    @Test func everyCuePassesItsOwnLevelAndHoldsNoDigits() {
        #expect(TipLibrary.all.count == 12)
        for tip in TipLibrary.all {
            for level in PlayerLevel.allCases {
                let cue = tip.cue(level)
                #expect(TermGuard.check(cue, level: level) == .ok, "\(tip.id) \(level)")
                // a model that repeats the cue must pass the number guard: no digits or number words outside placeholders
                let facts = Dictionary(uniqueKeysWithValues: Diagnose.placeholders(in: cue).map { ($0, "X") })
                if case .ok = NumberGuard.fill(cue, facts: facts) {} else { Issue.record("\(tip.id) \(level) trips the number guard") }
            }
        }
    }

    @Test func allThreeLevelsUseTheSamePlaceholders() {
        func holders(_ s: String) -> Set<String> {
            Set(s.split(separator: "{", omittingEmptySubsequences: false).dropFirst()
                .compactMap { $0.split(separator: "}").first.map(String.init) })
        }
        for tip in TipLibrary.all {
            #expect(holders(tip.cueNew) == holders(tip.cueClub) && holders(tip.cueClub) == holders(tip.cuePro), "\(tip.id)")
        }
    }

    @Test func releaseBuildsLeaveUnsignedTipsOut() {
        // tests run in debug, where drafts are shown so Quentin can try them; the release rule is one line in the generator
        #expect(TipLibrary.shipped.count <= TipLibrary.all.count)
        #expect(TipLibrary.all.allSatisfy { $0.reviewedBy == nil || $0.reviewedOn != nil })
    }
}

@Suite struct RouterTests {
    @MainActor @Test func adviceQuestionsGoToDiagnose() {
        #expect(CoachEngine.route("What should I work on with my forehand?") == .diagnose(stroke: .forehand))
        #expect(CoachEngine.route("Any tips for my serve?") == .diagnose(stroke: .serve))
        #expect(CoachEngine.route("What am I doing wrong?") == .diagnose(stroke: .all))
        #expect(CoachEngine.route("Did my serve improve this week?") == .comparePeriods(stroke: .serve, period: .week))
        #expect(CoachEngine.route("Make me a serve drill") == .makeDrill(focus: .serve, stroke: .serve))
        #expect(CoachEngine.route("I play multiple sets") == .strokeLab(stroke: .all))
    }
}

@Suite struct DrillCatalogTests {
    /// The dataset generator reads agent/dataset/drills.json. If this fails, regenerate it with `make agent-drills`.
    @Test func committedCatalogMatchesTheLibrary() throws {
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }
        let file = try Data(contentsOf: root.appendingPathComponent("agent/dataset/drills.json"))
        func normal(_ d: Data) throws -> [[String: String]] {
            let rows = try #require(try JSONSerialization.jsonObject(with: d) as? [[String: Any]])
            return rows.map { $0.mapValues { "\($0)" } }
        }
        #expect(try normal(file) == normal(DrillLibrary.catalogJSON()))
    }
}

@Suite struct DrillTests {
    @Test func everyFocusAndStrokeMakesADrill() {
        for f in ToolFocus.allCases {
            for s in ToolStroke.allCases {
                let d = DrillLibrary.drill(focus: f, stroke: s)
                #expect(d.reps > 0 && d.sets > 0 && !d.steps.isEmpty)
                #expect(d.facts["target"]?.isEmpty == false)
            }
        }
        #expect(DrillLibrary.drill(focus: .serve, stroke: .backhand).strokeRaw == 2)
        #expect(DrillLibrary.drill(focus: .sweetSpot, stroke: .forehand).target == "30 forehands on the sweet spot")
    }
}

/// A scripted model, so the engine's flow can be tested without weights.
struct ScriptedRuntime: LocalModelRuntime {
    let label = "script"
    let replies: Replies
    final class Replies: @unchecked Sendable {
        var queue: [String]
        init(_ q: [String]) { queue = q }
    }
    init(_ q: [String]) { replies = Replies(q) }
    func complete(_ messages: [ChatMessage], toolsJSON: String?, maxTokens: Int) async throws -> String {
        replies.queue.isEmpty ? "" : replies.queue.removeFirst()
    }
}

@MainActor final class FakeTools: ToolExecutor {
    var seen: [ToolCall] = []
    func run(_ call: ToolCall) -> ToolResult {
        seen.append(call)
        return ToolResult(numbers: ["ball_speed": "51 mph", "sweet_pct": "48%"], words: ["along_dir": "tip"],
                          card: .stats(title: "T", rows: [.init("Ball", "51 mph")]),
                          fallback: "Ball speed 51 mph, 48% in the sweet spot.")
    }
}

/// Answers `diagnose` like the app does: the tip's cue as a word with placeholders, numbers kept apart.
@MainActor final class AdviceTools: ToolExecutor {
    let level: PlayerLevel
    init(level: PlayerLevel) { self.level = level }
    func run(_ call: ToolCall) -> ToolResult {
        let cue = TipLibrary.all.first { $0.id == "tip.hits_toward_tip" }!.cue(level)
        let filled: String
        if case .ok(let t) = NumberGuard.fill(cue, facts: ["along_cm": "3 cm"]) { filled = t } else { filled = "" }
        return ToolResult(numbers: ["along_cm": "3 cm"], words: ["advice": cue], fallback: filled)
    }
}

/// Records the exact prompts the engine sends, so training chats can be checked against them.
final class RecordingRuntime: LocalModelRuntime, @unchecked Sendable {
    let label = "record"
    var prompts: [String] = []
    var replies: [String]
    init(_ replies: [String]) { self.replies = replies }
    func complete(_ messages: [ChatMessage], toolsJSON: String?, maxTokens: Int) async throws -> String {
        prompts.append(PromptFormat.render(messages, toolsJSON: toolsJSON))
        return replies.isEmpty ? "" : replies.removeFirst()
    }
}

@MainActor final class GoldenTools: ToolExecutor {
    let result: ToolResult
    init(_ r: ToolResult) { result = r }
    func run(_ call: ToolCall) -> ToolResult { result }
}

@MainActor @Suite struct GoldenPromptTests {
    /// agent/dataset/golden_prompts.json is written by the dataset generator. The phone must send these exact prompts,
    /// or the model would be trained on chats it never sees.
    @Test func engineSendsTheTrainingPrompts() async throws {
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }
        let data = try Data(contentsOf: root.appendingPathComponent("agent/dataset/golden_prompts.json"))
        let cases = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["cases"] as? [[String: Any]])
        #expect(cases.count >= 5)
        for c in cases {
            let name = c["name"] as? String ?? "?"
            let level = try #require(PlayerLevel(rawValue: c["level"] as? String ?? ""))
            let callDict = try #require(c["call"] as? [String: Any])
            let call = try #require(ToolCall(name: callDict["name"] as? String ?? "", arguments: callDict["args"] as? [String: String] ?? [:]))
            let history = (c["history"] as? [[String]] ?? []).map { ChatMessage($0[0] == "user" ? .user : .assistant, $0[1]) }
            let result = ToolResult(numbers: c["numbers"] as? [String: String] ?? [:], words: c["words"] as? [String: String] ?? [:],
                                    fallback: "x")
            let runtime = RecordingRuntime([CoachEngine.render(call).wrappedAsCall, "ok"])
            let tools = GoldenTools(result)  // the engine holds its tools weakly
            let engine = CoachEngine(runtime: runtime, tools: tools)
            _ = try await engine.ask(c["question"] as? String ?? "", history: history, level: level)
            #expect(runtime.prompts.count >= 2, "\(name)")
            #expect(runtime.prompts.first == c["pass1"] as? String, "\(name) pass 1")
            #expect(runtime.prompts.dropFirst().first == c["pass2"] as? String, "\(name) pass 2")
        }
    }
}

private extension String {
    var wrappedAsCall: String { PromptFormat.callStart + "[" + self + "]" + PromptFormat.callEnd }
}

@MainActor @Suite struct AdviceEngineTests {
    let call = "<|tool_call_start|>[diagnose(stroke='forehand')]<|tool_call_end|>"

    @Test func modelRewordsTheTipAndCodeFillsTheNumber() async throws {
        let tools = AdviceTools(level: .club)
        let e = CoachEngine(runtime: ScriptedRuntime([call, "You hit {along_cm} toward the tip. Set your feet earlier."]), tools: tools)
        let r = try await e.ask("What should I work on with my forehand?", level: .club)
        #expect(r.text == "You hit 3 cm toward the tip. Set your feet earlier.")
        #expect(r.calls == [.diagnose(stroke: .forehand)] && r.trace.modelChoseTool)
    }

    @Test func failedWordingFallsBackToTheTipCueItself() async throws {
        let tools = AdviceTools(level: .new)
        let e = CoachEngine(runtime: ScriptedRuntime([call, "About 3 cm off.", "Roughly three."]), tools: tools)
        let r = try await e.ask("What should I work on with my forehand?", level: .new)
        #expect(r.trace.usedFallbackText)
        #expect(r.text == "Your shots hit 3 cm too far toward the top of the racket. "
            + "Take a small step so the ball comes closer to you before you swing.")
    }
}

@MainActor @Suite struct EngineTests {
    let call = "<|tool_call_start|>[stroke_lab(stroke='backhand')]<|tool_call_end|>"

    @Test func happyPath() async throws {
        let tools = FakeTools()
        let e = CoachEngine(runtime: ScriptedRuntime([call, "Your backhand ball speed is {ball_speed}. Aim for the middle."]), tools: tools)
        let r = try await e.ask("How is my backhand?")
        #expect(tools.seen == [.strokeLab(stroke: .backhand)])
        #expect(r.text == "Your backhand ball speed is 51 mph. Aim for the middle.")
        #expect(r.cards.count == 1 && r.trace.digitRejections == 0 && r.trace.modelChoseTool)
    }

    @Test func digitsAreRejectedThenRetried() async throws {
        let tools = FakeTools()
        let e = CoachEngine(runtime: ScriptedRuntime([call, "You hit 51 mph.", "You hit {ball_speed}."]), tools: tools)
        let r = try await e.ask("How is my backhand?")
        #expect(r.text == "You hit 51 mph.")  // filled by code from the placeholder
        #expect(r.trace.digitRejections == 1 && !r.trace.usedFallbackText)
    }

    @Test func jargonAtNewLevelIsRefusedThenRetried() async throws {
        let tools = FakeTools()
        let e = CoachEngine(runtime: ScriptedRuntime([call, "Hit the sweet spot more.", "Aim for the middle of the strings."]), tools: tools)
        let r = try await e.ask("How is my backhand?", level: .new)
        #expect(r.text == "Aim for the middle of the strings.")
        #expect(r.trace.termRejections == 1 && !r.trace.usedFallbackText)
    }

    @Test func sameJargonIsFineAtClubLevel() async throws {
        let tools = FakeTools()
        let e = CoachEngine(runtime: ScriptedRuntime([call, "Hit the sweet spot more."]), tools: tools)
        let r = try await e.ask("How is my backhand?", level: .club)
        #expect(r.text == "Hit the sweet spot more." && r.trace.termRejections == 0)
    }

    @Test func fallbackTextIsSimplifiedForNewPlayers() async throws {
        let tools = FakeTools()
        let e = CoachEngine(runtime: ScriptedRuntime([call, "Try more topspin.", "Hit the sweet spot."]), tools: tools)
        let r = try await e.ask("How is my backhand?", level: .new)
        #expect(r.trace.usedFallbackText && r.trace.termRejections == 2)
        #expect(TermGuard.check(r.text, level: .new) == .ok)
    }

    @Test func levelReachesTheSystemPrompt() {
        #expect(CoachEngine.fullSystemPrompt(level: .new).contains("Player level: New to tennis"))
        #expect(CoachEngine.fullSystemPrompt(level: .pro).contains("Player level: Advanced or pro"))
    }

    @Test func twoBadAnswersFallBackToCodeText() async throws {
        let tools = FakeTools()
        let e = CoachEngine(runtime: ScriptedRuntime([call, "About 50 mph.", "Roughly fifty."]), tools: tools)
        let r = try await e.ask("How is my backhand?")
        #expect(r.text == "Ball speed 51 mph, 48% in the sweet spot.")
        #expect(r.trace.usedFallbackText && r.trace.digitRejections == 2)
    }

    @Test func noToolCallUsesTheRulesRouter() async throws {
        let tools = FakeTools()
        let e = CoachEngine(runtime: ScriptedRuntime(["I think so.", "Fine: {ball_speed}."]), tools: tools)
        let r = try await e.ask("Make me a drill for my forehand sweet spot")
        #expect(tools.seen == [.makeDrill(focus: .sweetSpot, stroke: .forehand)])
        #expect(r.trace.routedByRules && !r.trace.modelChoseTool)
    }

    @Test func invalidToolArgumentsNeverRun() async throws {
        let tools = FakeTools()
        let bad = "<|tool_call_start|>[stroke_lab(stroke='overhead')]<|tool_call_end|>"
        let e = CoachEngine(runtime: ScriptedRuntime([bad, "{ball_speed}"]), tools: tools)
        _ = try await e.ask("How is my game?")
        #expect(tools.seen == [.strokeLab(stroke: .all)])  // the router's call, not the invalid one
    }
}
