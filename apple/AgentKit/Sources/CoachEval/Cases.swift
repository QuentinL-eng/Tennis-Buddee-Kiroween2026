// Eval on the dataset's cases (requirement CQ-14, CQ-15): agent/eval/cases-dev.json or cases-test.json.
// Each case has the player's level, the question, an optional earlier turn, the call a good coach makes, and the facts the
// tool returns. The real model runs through the real CoachEngine; code scores it.
import AgentKit
import AgentKitLlama
import Foundation

struct EvalCase {
    let id: String
    let level: PlayerLevel
    let question: String
    let history: [ChatMessage]
    let call: ToolCall
    let result: ToolResult
    /// For `diagnose` with advice: the cue the answer must carry (its numbers are what we look for in the final text).
    let cueFacts: [String]
}

@MainActor final class FixedTools: ToolExecutor {
    var result = ToolResult(fallback: "")
    func run(_ call: ToolCall) -> ToolResult { result }
}

func loadCases(_ path: String) throws -> [EvalCase] {
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    let rows = try (JSONSerialization.jsonObject(with: data) as? [String: Any])?["cases"] as? [[String: Any]] ?? []
    return rows.compactMap { d in
        guard let id = d["id"] as? String, let level = PlayerLevel(rawValue: d["level"] as? String ?? ""),
              let q = d["question"] as? String, let c = d["call"] as? [String: Any],
              let call = ToolCall(name: c["name"] as? String ?? "", arguments: c["args"] as? [String: String] ?? [:]) else { return nil }
        let history = (d["history"] as? [[String]] ?? []).map { ChatMessage($0[0] == "user" ? .user : .assistant, $0[1]) }
        let words = d["words"] as? [String: String] ?? [:]
        let result = ToolResult(numbers: d["numbers"] as? [String: String] ?? [:], words: words, fallback: d["fallback"] as? String ?? "")
        let facts = Array(Diagnose.placeholders(in: words["advice"] ?? "")).sorted()
        return EvalCase(id: id, level: level, question: q, history: history, call: call, result: result, cueFacts: facts)
    }
}

@MainActor func runCases(modelPath: String, casesPath: String, outPath: String?, limit: Int?) async throws -> Int32 {
    var cases = try loadCases(casesPath)
    if let limit { cases = Array(cases.prefix(limit)) }
    let start = Date()
    let runtime = try LlamaRuntime(modelPath: modelPath)
    print("loaded in \(String(format: "%.1f", Date().timeIntervalSince(start))) s, \(cases.count) cases")
    let tools = FixedTools()
    let engine = CoachEngine(runtime: runtime, tools: tools)
    var right = 0, toolOnly = 0, fallbacks = 0, digit = 0, termRaw = 0, labelRaw = 0, termFinal = 0
    var tipTotal = 0, tipRight = 0
    var targetTotal = 0, targetRight = 0, measuredTotal = 0, measuredRight = 0, stepsTotal = 0, stepsRight = 0, extraSteps = 0
    var seconds: [Double] = []
    var rows: [[String: Any]] = []
    for c in cases {
        tools.result = c.result
        let t0 = Date()
        let r = try await engine.ask(c.question, history: c.history, level: c.level)
        let dt = Date().timeIntervalSince(t0)
        seconds.append(dt)
        let callOK = r.trace.modelChoseTool && r.calls.first == c.call
        right += callOK ? 1 : 0
        toolOnly += (r.trace.modelChoseTool && r.calls.first?.name == c.call.name) ? 1 : 0
        fallbacks += r.trace.usedFallbackText ? 1 : 0
        digit += r.trace.digitRejections
        termRaw += r.trace.termRejections
        labelRaw += r.trace.labelRejections
        let finalOK = TermGuard.check(r.text, level: c.level) == .ok
        termFinal += finalOK ? 0 : 1
        var tipOK: Bool?
        if !c.cueFacts.isEmpty {
            // the answer must carry every number the vetted tip is about, as the code formatted it
            let facts = c.result.numbers.merging(c.result.words) { a, _ in a }
            tipOK = c.cueFacts.allSatisfy { k in facts[k].map { r.text.contains($0) } ?? false }
            tipTotal += 1
            tipRight += tipOK == true ? 1 : 0
        }
        // CV-12: layer 2 target, layer 3 measured gaps, layer 3 coached steps without invented extras
        let v3 = AdviceGuard.score(r.text, result: c.result)
        if let ok = v3.targetOK { targetTotal += 1; targetRight += ok ? 1 : 0 }
        if let ok = v3.measuredOK { measuredTotal += 1; measuredRight += ok ? 1 : 0 }
        if let ok = v3.stepsOK { stepsTotal += 1; stepsRight += ok ? 1 : 0; extraSteps += v3.extraSteps }
        print("\(callOK ? "OK  " : "MISS") \(String(format: "%4.1f", dt))s [\(c.level.rawValue)] \(c.question)")
        if !callOK { print("      want \(c.call)  got \(r.calls)  raw: \(r.trace.rawFirst.prefix(80))") }
        rows.append(["id": c.id, "level": c.level.rawValue, "question": c.question, "call_ok": callOK, "fallback": r.trace.usedFallbackText,
                     "digit_rejections": r.trace.digitRejections, "term_rejections": r.trace.termRejections,
                     "label_rejections": r.trace.labelRejections, "final_term_ok": finalOK,
                     "tip_ok": tipOK as Any, "target_ok": v3.targetOK as Any, "measured_ok": v3.measuredOK as Any,
                     "steps_ok": v3.stepsOK as Any, "label_order_ok": v3.labelOrderOK, "extra_steps": v3.extraSteps,
                     "seconds": dt, "answer": r.text, "raw_call": r.trace.rawFirst, "raw_text": r.trace.rawSecond])
    }
    let n = Double(max(cases.count, 1))
    let sorted = seconds.sorted()
    let targetAcc = targetTotal == 0 ? 1.0 : Double(targetRight) / Double(targetTotal)
    let measuredAcc = measuredTotal == 0 ? 1.0 : Double(measuredRight) / Double(measuredTotal)
    let stepsAcc = stepsTotal == 0 ? 1.0 : Double(stepsRight) / Double(stepsTotal)
    let summary: [String: Any] = [
        "model": modelPath, "cases": casesPath, "count": cases.count, "call_accuracy": Double(right) / n, "tool_only_accuracy": Double(toolOnly) / n,
        "fallback_rate": Double(fallbacks) / n, "tip_accuracy": tipTotal == 0 ? 1.0 : Double(tipRight) / Double(tipTotal), "tip_cases": tipTotal,
        "target_accuracy": targetAcc, "target_cases": targetTotal,
        "measured_gap_accuracy": measuredAcc, "measured_cases": measuredTotal,
        "steps_accuracy": stepsAcc, "steps_cases": stepsTotal, "extra_steps": extraSteps,
        "digit_rejections": digit, "label_rejections": labelRaw, "raw_term_rejection_rate": Double(termRaw) / n, "final_term_violations": termFinal,
        "seconds_median": sorted.isEmpty ? 0 : sorted[sorted.count / 2], "seconds_p90": sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count) * 0.9)],
    ]
    let pass = (summary["call_accuracy"] as! Double) >= 0.90 && (summary["fallback_rate"] as! Double) <= 0.10
        && (summary["tip_accuracy"] as! Double) >= 0.85 && termFinal == 0
        && targetAcc >= 0.90 && measuredAcc == 1.0 && stepsAcc >= 0.85
    print(String(format: "call %.2f (tool only %.2f)  fallback %.2f  tip %.2f (%d)  target %.2f (%d)  measured %.2f (%d)  steps %.2f (%d, +%d extra)  term refusals %.2f  label refusals %d  final term violations %d  median %.1fs  -> %@",
                 summary["call_accuracy"] as! Double, summary["tool_only_accuracy"] as! Double, summary["fallback_rate"] as! Double,
                 summary["tip_accuracy"] as! Double, tipTotal, targetAcc, targetTotal, measuredAcc, measuredTotal,
                 stepsAcc, stepsTotal, extraSteps, summary["raw_term_rejection_rate"] as! Double, labelRaw, termFinal,
                 summary["seconds_median"] as! Double, pass ? "PASS" : "FAIL"))
    if let outPath {
        let out: [String: Any] = ["summary": summary, "pass": pass, "cases": rows]
        try JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: outPath))
    }
    return pass ? 0 : 1
}
