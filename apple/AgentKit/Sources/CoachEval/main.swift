// Coach eval harness (CO-9): the real model through the real CoachEngine, with canned tool results.
// Usage: tb-coach-eval <model.gguf> <questions.yaml> [out.json]
// The questions file is read with a tiny line parser (one `{ q: ..., call: ..., args: {...} }` per line).
import AgentKit
import AgentKitLlama
import Foundation

struct Case {
    let q: String
    let call: String
    let args: [String: String]
}

func parse(_ path: String) throws -> [Case] {
    let text = try String(contentsOfFile: path, encoding: .utf8)
    return text.split(separator: "\n").compactMap { line -> Case? in
        let l = line.trimmingCharacters(in: .whitespaces)
        guard l.hasPrefix("- {"), let qr = l.range(of: "q: \""), let qe = l[qr.upperBound...].firstIndex(of: "\""),
              let cr = l.range(of: "call: \""), let ce = l[cr.upperBound...].firstIndex(of: "\""),
              let ar = l.range(of: "args: {"), let ae = l[ar.upperBound...].firstIndex(of: "}") else { return nil }
        var args: [String: String] = [:]
        for kv in l[ar.upperBound..<ae].split(separator: ",") {
            let p = kv.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
            if p.count == 2 { args[p[0]] = p[1] }
        }
        return Case(q: String(l[qr.upperBound..<qe]), call: String(l[cr.upperBound..<ce]), args: args)
    }
}

/// Canned results shaped like the app's: numbers only as placeholders to the model.
@MainActor final class CannedTools: ToolExecutor {
    /// The level the question is asked at, so canned advice reads like the app's.
    var level = PlayerLevel.default

    func run(_ call: ToolCall) -> ToolResult {
        switch call {
        case .makeDrill(let f, let s):
            let d = DrillLibrary.drill(focus: f, stroke: s)
            return ToolResult(numbers: ["reps": "\(d.reps)", "sets": "\(d.sets)", "rest_s": "\(d.restSeconds) s", "target": d.target],
                              words: ["drill_title": d.title], card: .drill(d), fallback: "Here is a drill for you: \(d.title). Tap Start drill when you're ready.")
        case .lastShot:
            return ToolResult(numbers: ["ball_speed": "42 mph", "along_cm": "3 cm", "across_cm": "1 cm"],
                              words: ["stroke": "forehand", "spin_type": "flat", "along_dir": "toward the tip",
                                      "across_dir": "left of center"], fallback: "Last shot: forehand, 42 mph.")
        case .sessionSummary:
            return ToolResult(numbers: ["shots": "64", "minutes": "38 min", "swing_speed": "33 mph", "ball_speed": "45 mph"],
                              words: ["title": "Evening practice", "top_stroke": "forehand"], fallback: "64 shots in 38 min.")
        case .comparePeriods:
            return ToolResult(numbers: ["ball_speed": "47 mph", "ball_change": "+3 mph", "spin_rpm": "1600 rpm",
                                        "spin_change": "-90 rpm", "sweet_pct": "48%", "sweet_change": "+5%"],
                              words: ["direction": "better", "period": "this month"], fallback: "Ball speed 47 mph, up 3 mph.")
        case .diagnose:
            let tip = TipLibrary.all.first { $0.id == "tip.hits_toward_tip" }!
            let st = tip.steps(level)
            let stepsText = "Try this: \(st.change) \(st.feel) \(st.check)"
            var words = ["advice": tip.cue(level), "steps": stepsText]
            var numbers = ["along_cm": "4 cm"]
            if let t = tip.target {
                words["target"] = t.cue(level)
                numbers["target_change"] = "4 cm"
            }
            return ToolResult(numbers: numbers, words: words,
                              card: .drill(DrillLibrary.drill(focus: tip.drillFocus, stroke: .forehand)),
                              fallback: "Contact is 4 cm toward the tip. Target: bring your contact 4 cm closer to the middle. \(stepsText) Tap Start drill to practise it.")
        case .strokeLab:
            return ToolResult(numbers: ["shots": "318", "sweet_pct": "48%", "along_cm": "4 cm", "across_cm": "2 cm",
                                        "ball_speed": "51 mph", "spin_rpm": "1600 rpm", "fade_pct": "8%", "fade_after_shot": "60"],
                              words: ["stroke": "backhand", "along_dir": "toward the tip", "across_dir": "left of center",
                                      "top_spin_type": "flat"], fallback: "318 shots, 48% on the sweet spot.")
        }
    }
}

func matches(_ c: ToolCall, _ want: Case) -> Bool {
    guard c.name == want.call else { return false }
    let got: [String: String] = switch c {
    case .strokeLab(let s): ["stroke": s.rawValue]
    case .comparePeriods(let s, let p): ["stroke": s.rawValue, "period": p.rawValue]
    case .makeDrill(let f, let s): ["focus": f.rawValue, "stroke": s.rawValue]
    case .diagnose(let s): ["stroke": s.rawValue]
    case .lastShot, .sessionSummary: [:]
    }
    // args not listed are free; "a|b" accepts either
    return want.args.allSatisfy { k, v in v.split(separator: "|").contains { got[k] == String($0) } }
}

@MainActor func run() async throws -> Int32 {
    let a = CommandLine.arguments
    if a.count == 3, a[1] == "--drills" {  // make agent-drills: the catalogue the dataset generator reads
        try DrillLibrary.catalogJSON().write(to: URL(fileURLWithPath: a[2]))
        return 0
    }
    guard a.count >= 3 else {
        FileHandle.standardError.write(Data(("usage: tb-coach-eval <model.gguf> <questions.yaml> [out.json]\n"
            + "       tb-coach-eval <model.gguf> <cases-dev.json> [out.json] [limit]\n").utf8))
        return 2
    }
    if a[2].hasSuffix(".json") {  // the dataset's cases: levels, follow-ups, tips (CQ-14, CQ-15)
        return try await runCases(modelPath: a[1], casesPath: a[2], outPath: a.count >= 4 ? a[3] : nil, limit: a.count >= 5 ? Int(a[4]) : nil)
    }
    let cases = try parse(a[2])
    let start = Date()
    let runtime = try LlamaRuntime(modelPath: a[1])
    print("loaded in \(String(format: "%.1f", Date().timeIntervalSince(start))) s, \(cases.count) questions")
    let tools = CannedTools()
    let engine = CoachEngine(runtime: runtime, tools: tools)
    var right = 0, fallbacks = 0, rejections = 0
    var rows: [[String: Any]] = []
    for c in cases {
        let t0 = Date()
        let r = try await engine.ask(c.q)
        let ok = r.trace.modelChoseTool && r.calls.first.map { matches($0, c) } == true
        right += ok ? 1 : 0
        fallbacks += r.trace.usedFallbackText ? 1 : 0
        rejections += r.trace.digitRejections
        let secs = Date().timeIntervalSince(t0)
        print("\(ok ? "OK  " : "MISS") \(String(format: "%4.1f", secs))s  \(c.q)")
        print("      call: \(r.calls.map(\.name)) \(r.trace.routedByRules ? "(rules)" : "")  raw: \(r.trace.rawFirst.prefix(90))")
        print("      say:  \(r.text)\(r.trace.usedFallbackText ? "  [app text]" : "")")
        rows.append(["q": c.q, "want": c.call, "ok": ok, "routed": r.trace.routedByRules, "fallback": r.trace.usedFallbackText,
                     "digit_rejections": r.trace.digitRejections, "seconds": secs, "raw_call": r.trace.rawFirst,
                     "raw_text": r.trace.rawSecond, "answer": r.text])
    }
    let acc = Double(right) / Double(max(cases.count, 1)), fb = Double(fallbacks) / Double(max(cases.count, 1))
    let pass = acc >= 0.8 && fb <= 0.2
    print(String(format: "call accuracy %.2f  fallback rate %.2f  digit rejections %d  -> %@", acc, fb, rejections,
                 pass ? "PASS" : "FAIL"))
    if a.count >= 4 {
        let out: [String: Any] = ["model": a[1], "call_accuracy": acc, "fallback_rate": fb, "digit_rejections": rejections,
                                  "pass": pass, "cases": rows]
        try JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: a[3]))
    }
    return pass ? 0 : 1
}

let code = try await run()
exit(code)
