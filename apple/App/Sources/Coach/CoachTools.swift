import AgentKit
import Foundation

/// Where the coach keeps the last check of each tip (CV-10). The app's `Persistence` is the one implementation.
@MainActor
protocol TipLog: AnyObject {
    func lastTipCheck(tipId: String, stroke: String, before day: Date) -> Double?
    func recordTipCheck(tipId: String, stroke: String, day: Date, value: Double)
}

extension Persistence: TipLog {}

/// The coach's tools, answered from the app's own stored shots (CO-3). Every number is made and formatted here;
/// the model only sees placeholder names for them.
@MainActor
final class CoachTools: ToolExecutor {
    let insights: InsightsStore
    private let history: HistoryStore
    let settings: SettingsStore
    let tipLog: TipLog?
    var now: () -> Date = Date.init

    init(insights: InsightsStore, history: HistoryStore, settings: SettingsStore, tipLog: TipLog? = nil) {
        self.insights = insights
        self.history = history
        self.settings = settings
        self.tipLog = tipLog
    }

    var unit: SpeedUnit { settings.speedUnit }
    func speed(_ mps: Double) -> String { "\(unit.format(mps)) \(unit.label)" }
    func cm(_ m: Double) -> String { "\(Int((abs(m) * 100).rounded())) cm" }
    func pct(_ f: Double) -> String { "\(Int((f * 100).rounded()))%" }
    func rpm(_ v: Double) -> String { "\(Int(v.rounded())) rpm" }
    static let strokeNames = ["forehand", "backhand", "serve", "volley"]
    static let spinNames = ["topspin", "flat", "slice"]

    static func filter(_ s: ToolStroke) -> StrokeLab.Filter {
        switch s {
        case .all: .all
        case .forehand: .forehand
        case .backhand: .backhand
        case .serve: .serve
        case .volley: .volley
        }
    }

    func run(_ call: ToolCall) -> ToolResult {
        insights.reload()
        let result: ToolResult
        switch call {
        case .strokeLab(let s): result = strokeLab(Self.filter(s))
        case .lastShot: result = lastShot()
        case .sessionSummary: result = sessionSummary()
        case .comparePeriods(let s, let p): result = compare(Self.filter(s), days: p == .week ? 7 : 30)
        case .makeDrill(let f, let s): result = drill(DrillLibrary.drill(focus: f, stroke: s))
        case .diagnose(let s):
            result = diagnose(s)
        }
        return forLevel(result, settings.playerLevel)
    }

    /// CQ-2: the plain words a tool hands the model ("topspin", a drill's name) follow the player's level, so the model
    /// is never shown a word it may not say. The advice line is already written for the level, so it stays as is.
    /// Facts already written for the level by the tip library; they are not simplified again.
    static let levelTexts: Set<String> = ["advice", "target", "measured", "steps", "progress"]

    func forLevel(_ r: ToolResult, _ level: PlayerLevel) -> ToolResult {
        var out = r
        out.words = r.words.reduce(into: [:]) { $0[$1.key] = Self.levelTexts.contains($1.key) ? $1.value : TermGuard.simplify($1.value, level: level) }
        out.numbers = r.numbers.mapValues { TermGuard.simplify($0, level: level) }
        out.fallback = TermGuard.simplify(r.fallback, level: level)
        return out
    }

    func none(_ what: String) -> ToolResult {
        ToolResult(words: ["note": "no shots yet"], fallback: "There are no \(what) yet. Hit a few balls and ask again.")
    }

    private func strokeLab(_ f: StrokeLab.Filter) -> ToolResult {
        strokeLabResult(insights.lab(f, unit: unit, now: now()), f)
    }

    func strokeLabResult(_ lab: StrokeLab, _ f: StrokeLab.Filter) -> ToolResult {
        guard lab.shotCount > 0 else { return none(f == .all ? "shots" : f.label.lowercased() + "s") }
        var n: [String: String] = ["shots": "\(lab.shotCount)"]
        var w: [String: String] = ["stroke": f == .all ? "all strokes" : f.label.lowercased()]
        var rows: [CoachCard.Row] = [.init("Shots", "\(lab.shotCount)")]
        if let s = lab.sweetRate { n["sweet_pct"] = pct(s); rows.append(.init("Sweet spot", pct(s))) }
        if let a = lab.averageAlong {
            n["along_cm"] = cm(a)
            w["along_dir"] = a >= 0 ? "toward the tip" : "toward the throat"
            rows.append(.init("Hit spot", "\(cm(a)) \(w["along_dir"]!)"))
        }
        if let x = lab.averageAcross {
            n["across_cm"] = cm(x)
            w["across_dir"] = x >= 0 ? "left of center" : "right of center"
        }
        if let b = lab.averageBall { n["ball_speed"] = speed(b); rows.append(.init("Avg ball", speed(b))) }
        if let r = lab.averageSpinRpm { n["spin_rpm"] = rpm(r); rows.append(.init("Avg spin", rpm(r))) }
        if let m = lab.mostSpin { w["top_spin_type"] = m.name.lowercased(); rows.append(.init("Mostly", m.name)) }
        if let d = lab.drop {
            n["fade_pct"] = pct(d.fraction)
            n["fade_after_shot"] = "\(d.afterShot)"
            rows.append(.init("Speed fade", "\(pct(d.fraction)) after shot \(d.afterShot)"))
        } else {
            w["fade"] = "swing speed holds up"
        }
        let title = f == .all ? "Your shots" : "Your \(f.label.lowercased())"
        let fb = "\(title): \(lab.shotCount) shots" + (lab.averageBall.map { ", ball speed \(speed($0))" } ?? "")
            + (lab.sweetRate.map { ", \(pct($0)) on the sweet spot" } ?? "") + "."
        return ToolResult(numbers: n, words: w, card: .stats(title: title, rows: rows), fallback: fb)
    }

    private func lastShot() -> ToolResult {
        guard let s = insights.labShots.max(by: { $0.date < $1.date }) else { return none("shots") }
        return lastShotResult(s)
    }

    func lastShotResult(_ s: StrokeLab.Shot) -> ToolResult {
        let stroke = s.stroke < 4 ? Self.strokeNames[s.stroke] : "shot"
        let spin = s.spin < 3 ? Self.spinNames[s.spin] : "unknown"
        let along = s.along >= 0 ? "toward the tip" : "toward the throat"
        let across = s.across >= 0 ? "left of center" : "right of center"
        let n = ["ball_speed": speed(s.ballSpeed), "along_cm": cm(s.along), "across_cm": cm(s.across)]
        let w = ["stroke": stroke, "spin_type": spin, "along_dir": along, "across_dir": across]
        let rows: [CoachCard.Row] = [.init("Stroke", stroke.capitalized), .init("Spin", spin.capitalized),
                                     .init("Ball speed", speed(s.ballSpeed)), .init("Hit spot", "\(cm(s.along)) \(along)")]
        return ToolResult(numbers: n, words: w, card: .stats(title: "Last shot", rows: rows),
                          fallback: "Last shot: \(stroke), \(spin), \(speed(s.ballSpeed)), \(cm(s.along)) \(along).")
    }

    private func sessionSummary() -> ToolResult {
        history.reload()
        guard let s = history.sessions.first else { return none("sessions") }
        let shots = insights.labShots.filter { $0.session == s.id }
        let top = Dictionary(grouping: shots.filter { $0.stroke < 4 }, by: \.stroke).max(by: { $0.value.count < $1.value.count })
        return sessionSummaryResult(title: s.title, shots: s.swingCount, seconds: s.durationSeconds, swing: s.averageSwingSpeed,
                                    ball: StrokeLab.mean(shots.map(\.ballSpeed)), topStroke: top.map { Self.strokeNames[$0.key] })
    }

    func sessionSummaryResult(title: String, shots: Int, seconds: Double, swing: Double?, ball: Double?, topStroke: String?) -> ToolResult {
        let minutes = Int((seconds / 60).rounded())
        var n = ["shots": "\(shots)", "minutes": "\(minutes) min"]
        var w = ["title": title]
        var rows: [CoachCard.Row] = [.init("Shots", "\(shots)"), .init("Time", "\(minutes) min")]
        if let v = swing { n["swing_speed"] = speed(v); rows.append(.init("Avg swing", speed(v))) }
        if let b = ball { n["ball_speed"] = speed(b); rows.append(.init("Avg ball", speed(b))) }
        if let top = topStroke {
            w["top_stroke"] = top
            rows.append(.init("Most hit", top.capitalized))
        }
        return ToolResult(numbers: n, words: w, card: .stats(title: title, rows: rows),
                          fallback: "\(title): \(shots) shots in \(minutes) min.")
    }

    private func compare(_ f: StrokeLab.Filter, days: Int) -> ToolResult {
        // this period against the one just before it, same length
        compareResult(StrokeLab.compute(insights.labShots, filter: f, now: now(), days: days, speedUnit: unit), f, days: days)
    }

    func compareResult(_ recent: StrokeLab, _ f: StrokeLab.Filter, days: Int) -> ToolResult {
        guard recent.shotCount > 0 else { return none(f == .all ? "shots" : f.label.lowercased() + "s") }
        var n: [String: String] = [:]
        var w: [String: String] = ["period": days == 7 ? "this week" : "this month"]
        var rows: [CoachCard.Row] = []
        if let b = recent.averageBall { n["ball_speed"] = speed(b); rows.append(.init("Avg ball", speed(b))) }
        if let c = recent.ballChange {
            n["ball_change"] = (c >= 0 ? "+" : "-") + speed(abs(c))
            rows.append(.init("Change", n["ball_change"]!))
            let rel = (recent.averageBall ?? 0) > 0 ? c / (recent.averageBall ?? 1) : 0
            w["direction"] = rel > 0.02 ? "better" : rel < -0.02 ? "worse" : "about the same"
        } else {
            w["direction"] = "nothing to compare with yet"
        }
        if let r = recent.averageSpinRpm { n["spin_rpm"] = rpm(r) }
        if let c = recent.spinChangeRpm { n["spin_change"] = (c >= 0 ? "+" : "-") + rpm(abs(c)) }
        if let s = recent.sweetRate { n["sweet_pct"] = pct(s); rows.append(.init("Sweet spot", pct(s))) }
        let title = (days == 7 ? "This week" : "This month") + " vs before"
        return ToolResult(numbers: n, words: w, card: .stats(title: title, rows: rows),
                          fallback: "\(title): ball speed \(n["ball_speed"] ?? "--") (\(n["ball_change"] ?? "no change data")).")
    }

    private func drill(_ d: Drill) -> ToolResult {
        // the target names a count, so it reaches the model only as a placeholder
        ToolResult(numbers: ["reps": "\(d.reps)", "sets": "\(d.sets)", "rest_s": "\(d.restSeconds) s", "target": d.target],
                   words: ["drill_title": d.title], card: .drill(d),
                   fallback: "Here is a drill for you: \(d.title). \(d.sets) sets of \(d.reps) hits with \(d.restSeconds) s rest. "
                       + "Tap Start drill when you're ready.")
    }
}
