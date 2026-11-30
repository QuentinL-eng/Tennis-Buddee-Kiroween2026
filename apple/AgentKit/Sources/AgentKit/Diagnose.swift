import AgentTools

/// CQ-5: finds which vetted tips fit a stroke's stats. The rules are data (agent/tips/*.yaml, generated as
/// `TipLibrary`); this is the small evaluator. `agent/diagnose.py` is its twin for the dataset generator, and both
/// run the same cases in agent/tips/vectors.json.
public enum Diagnose {
    /// Tips that fit, the biggest issue first, at most `TipLibrary.maxTips`. Empty when the stroke has too few
    /// shots or nothing stands out. A rule whose stat is missing does not hold.
    public static func tips(stroke: ToolStroke, stats: [TipStat: Double], library: [Tip] = TipLibrary.shipped) -> [Tip] {
        guard let shots = stats[.shots], shots >= Double(TipLibrary.minShots) else { return [] }
        let fits = library.filter { tip in
            tip.strokes.contains(stroke) && tip.when.allSatisfy { holds($0, stats) }
        }
        // problems before praise, then the biggest gap (CV-1), then the fixed priority, then the id
        let sorted = fits.sorted { a, b in
            if (a.kind == .issue) != (b.kind == .issue) { return a.kind == .issue }
            let (ga, gb) = (gap(a, stats), gap(b, stats))
            if ga != gb { return ga > gb }
            return a.priority != b.priority ? a.priority > b.priority : a.id < b.id
        }
        return Array(sorted.prefix(TipLibrary.maxTips))
    }

    /// The `{names}` a piece of text uses, in any order.
    public static func placeholders(in text: String) -> Set<String> {
        var found: Set<String> = []
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            found.insert(String(rest[rest.index(after: open)..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return found
    }

    /// How far past its thresholds a tip's stats are, in units of each stat's scale. The biggest rule gap counts.
    static func gap(_ tip: Tip, _ stats: [TipStat: Double]) -> Double {
        tip.when.map { abs((stats[$0.stat] ?? $0.value) - $0.value) / $0.stat.scale }.max() ?? 0
    }

    static func holds(_ rule: TipRule, _ stats: [TipStat: Double]) -> Bool {
        guard let v = stats[rule.stat] else { return false }
        switch rule.op {
        case .less: return v < rule.value
        case .lessOrEqual: return v <= rule.value
        case .greater: return v > rule.value
        case .greaterOrEqual: return v >= rule.value
        }
    }
}
