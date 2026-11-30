import AgentKit
import Foundation

/// The `diagnose` tool: the three layers of advice (CV-1 to CV-10). agent/dataset/toolsim.py is its twin for the dataset
/// generator; both run the cases in agent/dataset/golden_tools.json.
extension CoachTools {
    /// The tool as the model calls it: the stroke's stored shots in, the answer's facts out. The tip's stat is logged once a
    /// day, and the next day's answer says how it moved (CV-10).
    func diagnose(_ s: ToolStroke) -> ToolResult {
        let filter = Self.filter(s)
        let at = now()
        let today = Calendar.current.startOfDay(for: at)
        let lab = insights.lab(filter, unit: unit, now: at)
        let samples = StrokeLab.recentShots(insights.labShots, filter: filter, now: at).map(\.sample)
        let result = diagnoseResult(lab, stroke: s, level: settings.playerLevel, gaps: { BestWorst.gaps(samples, metric: $0) },
                                    previous: { [tipLog] tip in
                                        tip.target.flatMap { _ in tipLog?.lastTipCheck(tipId: tip.id, stroke: s.rawValue, before: today) }
                                    })
        let stats = Self.tipStats(lab)
        if lab.shotCount >= TipLibrary.minShots, let tip = Diagnose.tips(stroke: s, stats: stats).first,
           let t = tip.target, let v = stats[t.stat] {
            tipLog?.recordTipCheck(tipId: tip.id, stroke: s.rawValue, day: today, value: v)
        }
        return result
    }

    /// The stats the tip rules read, from a stroke lab (the same numbers StrokeLab shows).
    static func tipStats(_ lab: StrokeLab) -> [TipStat: Double] {
        var stats: [TipStat: Double] = [.shots: Double(lab.shotCount), .fadePct: (lab.drop?.fraction ?? 0) * 100]
        if let v = lab.sweetRate { stats[.sweetPct] = v * 100 }
        if let a = lab.averageAlong { stats[.alongSignedCm] = a * 100 }
        if let x = lab.averageAcross { stats[.acrossAbsCm] = abs(x) * 100 }
        if let r = lab.averageSpinRpm { stats[.spinRpm] = r }
        if let v = lab.flatShare { stats[.flatPct] = v * 100 }
        if let c = lab.ballChange, let b = lab.averageBall, b - c > 0 { stats[.ballChangePct] = c / (b - c) * 100 }
        if let v = lab.ballSpread { stats[.spreadPct] = v * 100 }
        return stats
    }

    /// A tip stat as the app shows it: cm and percent and rpm from the stat's unit.
    func fmtStat(_ stat: TipStat, _ x: Double) -> String {
        switch stat.unit {
        case "cm": "\(Int(abs(x).rounded())) cm"
        case "percent": "\(Int(x.rounded()))%"
        default: "\(Int(x.rounded())) rpm"
        }
    }

    /// CV-4, CV-5: what the racket measured between the best and worst shots, only above each quantity's noise floor.
    func measuredLine(_ tip: Tip, shots: Int, gaps: [Gap]?) -> (text: String, numbers: [String: String])? {
        guard let m = tip.measure, let gaps, shots >= CompareConfig.minShots else { return nil }
        let order = GapQuantity.allCases
        let rows = gaps.filter { abs($0.delta) >= $0.quantity.floor }
            .sorted { a, b in
                let (ra, rb) = (abs(a.delta) / a.quantity.floor, abs(b.delta) / b.quantity.floor)
                return ra != rb ? ra > rb : order.firstIndex(of: a.quantity)! < order.firstIndex(of: b.quantity)!
            }
            .prefix(CompareConfig.maxReported)
        if rows.isEmpty { return ("The racket data does not explain what changes between your \(m.best) and your \(m.worst).", [:]) }
        var nums: [String: String] = [:], parts: [String] = []
        for (k, g) in rows.enumerated() {
            let by: String = switch g.quantity {
            case .swingSpeed: speed(abs(g.delta))
            case .ballSpin: "\(Int(abs(g.delta).rounded())) rpm"
            default: "\(Int(abs(g.delta).rounded()))\u{00B0}"
            }
            nums["gap\(k + 1)_by"] = by
            parts.append("your \(g.quantity.label) is {gap\(k + 1)_by} \(g.delta > 0 ? g.quantity.up : g.quantity.down)")
        }
        return ("Your data shows: on your \(m.best), " + parts.joined(separator: " and ") + " than on your \(m.worst).", nums)
    }

    /// CV-10: how the tip's stat moved since it was last checked, from code-made numbers only.
    func progressLine(_ tip: Tip, level: PlayerLevel, stats: [TipStat: Double], previous: Double?)
        -> (text: String, numbers: [String: String])? {
        guard let prev = previous, let t = tip.target, let now = stats[t.stat] else { return nil }
        let gain: Double = switch t.stat.better {
        case "nearer": abs(prev - t.goal) - abs(now - t.goal)
        case "lower": prev - now
        default: now - prev
        }
        let half = t.stat.scale / 2
        let word = gain > half ? "better" : gain < -half ? "worse" : "about the same"
        return ("Since I last checked, \(t.noun(level)) went from {prev_value} to {now_value}, which is \(word).",
                ["prev_value": fmtStat(t.stat, prev), "now_value": fmtStat(t.stat, now)])
    }

    /// The answer's facts for one stroke. `gaps` makes the best-vs-worst numbers for the tip's metric; `previous` gives
    /// the tip's stat at the last check, if any.
    func diagnoseResult(_ lab: StrokeLab, stroke s: ToolStroke, level: PlayerLevel,
                        gaps: (TipMetric) -> [Gap]?, previous: (Tip) -> Double?) -> ToolResult {
        diagnoseOutput(lab, stroke: s, level: level, gaps: gaps, previous: previous).result
    }

    /// `diagnoseResult` and the tip it chose (nil when there is none), so the Insights card shows exactly what the coach says.
    func diagnoseOutput(_ lab: StrokeLab, stroke s: ToolStroke, level: PlayerLevel,
                        gaps: (TipMetric) -> [Gap]?, previous: (Tip) -> Double?) -> (tip: Tip?, result: ToolResult) {
        let f = Self.filter(s)
        let what = f == .all ? "shots" : f.label.lowercased() + "s"
        guard lab.shotCount > 0 else { return (nil, none(what)) }
        guard lab.shotCount >= TipLibrary.minShots else {
            return (nil, ToolResult(words: ["note": "too few shots to see a pattern yet"],
                                    fallback: "I need at least \(TipLibrary.minShots) \(what) to find a pattern, and you have \(lab.shotCount). "
                                        + "Keep hitting and ask again."))
        }
        var n: [String: String] = ["shots": "\(lab.shotCount)"]
        var w: [String: String] = [:]
        if let v = lab.sweetRate { n["sweet_pct"] = pct(v) }
        if let a = lab.averageAlong { n["along_cm"] = cm(a); w["along_dir"] = a >= 0 ? "toward the tip" : "toward the throat" }
        if let x = lab.averageAcross { n["across_cm"] = cm(x); w["across_dir"] = x >= 0 ? "left of center" : "right of center" }
        if let r = lab.averageSpinRpm { n["spin_rpm"] = rpm(r) }
        if let v = lab.flatShare { n["flat_pct"] = pct(v) }
        if let d = lab.drop { n["fade_pct"] = pct(d.fraction); n["fade_after_shot"] = "\(d.afterShot)" }
        if let c = lab.ballChange, let b = lab.averageBall, b - c > 0 { n["ball_change"] = speed(abs(c)) }
        if let v = lab.ballSpread { n["spread_pct"] = pct(v) }

        let stats = Self.tipStats(lab)
        guard let tip = Diagnose.tips(stroke: s, stats: stats).first else {
            return (nil, ToolResult(words: ["note": "nothing stands out; offer a drill or more practice"],
                                    fallback: "Nothing stands out in your \(what) right now. Keep hitting, or ask me for a drill."))
        }
        // the main issue, then the exact change, what was measured, the coached steps and the progress since last time
        var texts: [(String, String)] = [("advice", tip.cue(level))]
        if let t = tip.target, let v = stats[t.stat] {
            texts.append(("target", t.cue(level)))
            n["target_change"] = fmtStat(t.stat, v - t.goal)
            n["target_goal"] = fmtStat(t.stat, t.goal)
        }
        if let m = tip.measure, let line = measuredLine(tip, shots: lab.shotCount, gaps: gaps(m.metric)) {
            texts.append(("measured", line.text))
            n.merge(line.numbers) { a, _ in a }
        }
        let st = tip.steps(level)
        texts.append(("steps", "Try this: \(st.change) \(st.feel) \(st.check)"))
        if let line = progressLine(tip, level: level, stats: stats, previous: previous(tip)) {
            texts.append(("progress", line.text))
            n.merge(line.numbers) { a, _ in a }
        }
        let used = texts.reduce(into: Set<String>()) { $0.formUnion(Diagnose.placeholders(in: $1.1)) }  // only facts the texts use
        var words = w.filter { used.contains($0.key) }
        for (k, v) in texts { words[k] = v }
        let facts = n.merging(w) { a, _ in a }
        let filled = texts.map { _, v -> String in
            if case .ok(let t) = NumberGuard.fill(v, facts: facts) { return t } else { return "" }
        }
        return (tip, ToolResult(numbers: n.filter { used.contains($0.key) }, words: words,
                                card: .drill(DrillLibrary.drill(focus: tip.drillFocus, stroke: s)),
                                fallback: filled.joined(separator: " ") + " Tap Start drill to practise it."))
    }

    /// What the Insights card shows for a stroke: the same tip, change and steps the coach gives, filled with code-made numbers.
    func advice(for filter: StrokeLab.Filter) -> Advice? {
        let stroke = ToolStroke(rawValue: filter == .all ? "all" : filter.label.lowercased()) ?? .all
        let at = now()
        let lab = insights.lab(filter, unit: unit, now: at)
        let samples = StrokeLab.recentShots(insights.labShots, filter: filter, now: at).map(\.sample)
        let today = Calendar.current.startOfDay(for: at)
        let level = settings.playerLevel
        let (tip, result) = diagnoseOutput(lab, stroke: stroke, level: level, gaps: { BestWorst.gaps(samples, metric: $0) },
                                           previous: { [tipLog] t in
                                               t.target.flatMap { _ in tipLog?.lastTipCheck(tipId: t.id, stroke: stroke.rawValue, before: today) }
                                           })
        return Self.makeAdvice(tip: tip, result: result, level: level, stroke: stroke)
    }

    /// The card's texts from a tool result: each fact's words with the numbers filled in by code.
    static func makeAdvice(tip: Tip?, result: ToolResult, level: PlayerLevel, stroke: ToolStroke) -> Advice? {
        guard let tip else { return nil }
        let facts = result.numbers.merging(result.words) { a, _ in a }
        func fill(_ key: String) -> String? {
            guard let text = result.words[key], case .ok(let t) = NumberGuard.fill(text, facts: facts) else { return nil }
            return t
        }
        let steps = tip.steps(level)
        return Advice(tipId: tip.id, title: tip.title, issue: fill("advice") ?? tip.title, target: fill("target"), measured: fill("measured"),
                      steps: [steps.change, steps.feel, steps.check], progress: fill("progress"), drillFocus: tip.drillFocus, stroke: stroke,
                      isIssue: tip.kind == .issue)
    }
}

extension StrokeLab.Shot {
    var sample: ShotSample {
        ShotSample(swingSpeed: swingSpeed, swingPath: swingPath, faceAngle: faceAngle, ballSpin: ballSpin * StrokeLab.rpmPerRadS,
                   ballSpeed: ballSpeed, along: along, across: across)
    }
}
