// GENERATED, DO NOT EDIT. Source: agent/tools.yaml
// tools.yaml sha256 9adc4997d2a0dd7e0a1e62504b2e5817a325d49fc325f2b4d1c4471c5960e763
// Regenerate with `make agent-tools`.

public enum AgentTools {
    public static let version = 1
    public static let sourceSHA256 = "9adc4997d2a0dd7e0a1e62504b2e5817a325d49fc325f2b4d1c4471c5960e763"
    /// Every tool as JSON schema, the list the model is shown.
    public static let schemaJSON = "[{\"name\":\"stroke_lab\",\"description\":\"Facts about one stroke over the last month - where it hits the strings, sweet spot rate, ball speed, spin, and whether swing speed fades late. Use for \\\"how is my forehand\\\", \\\"where do I hit the strings\\\", \\\"am I hitting the sweet spot\\\". Never use it for drills.\",\"parameters\":{\"type\":\"object\",\"properties\":{\"stroke\":{\"type\":\"string\",\"enum\":[\"all\",\"forehand\",\"backhand\",\"serve\",\"volley\"],\"description\":\"Which stroke; all for every stroke\"}},\"required\":[\"stroke\"]}},{\"name\":\"last_shot\",\"description\":\"Facts about the single most recent shot - stroke, spin type, ball speed and where it hit the strings. Use for \\\"my last shot\\\", \\\"that hit\\\", \\\"latest shot\\\".\",\"parameters\":{\"type\":\"object\",\"properties\":{},\"required\":[]}},{\"name\":\"session_summary\",\"description\":\"A summary of the most recent practice session - shots, time, swing and ball speed, most used stroke. Use for \\\"how was my session\\\", \\\"sum up today\\\", \\\"how did practice go\\\".\",\"parameters\":{\"type\":\"object\",\"properties\":{},\"required\":[]}},{\"name\":\"compare_periods\",\"description\":\"Compares a stroke this week or month with the week or month before. Use for \\\"am I getting better\\\", \\\"did I improve\\\", \\\"how does this week compare\\\".\",\"parameters\":{\"type\":\"object\",\"properties\":{\"stroke\":{\"type\":\"string\",\"enum\":[\"all\",\"forehand\",\"backhand\",\"serve\",\"volley\"],\"description\":\"Which stroke; all for every stroke\"},\"period\":{\"type\":\"string\",\"enum\":[\"week\",\"month\"],\"description\":\"week or month\"}},\"required\":[\"stroke\",\"period\"]}},{\"name\":\"diagnose\",\"description\":\"Finds what to work on for one stroke and returns one vetted piece of advice. Use for \\\"what should I work on\\\", \\\"what am I doing wrong\\\", \\\"how do I improve\\\", \\\"any tips\\\", \\\"why do I miss the middle\\\". Never use it when the player asks for a drill.\",\"parameters\":{\"type\":\"object\",\"properties\":{\"stroke\":{\"type\":\"string\",\"enum\":[\"all\",\"forehand\",\"backhand\",\"serve\",\"volley\"],\"description\":\"Which stroke; all for every stroke\"}},\"required\":[\"stroke\"]}},{\"name\":\"make_drill\",\"description\":\"Makes a practice drill. Use whenever the player asks for a drill, practice, exercise or plan, even if they also describe a problem. Pick the focus that matches the problem.\",\"parameters\":{\"type\":\"object\",\"properties\":{\"focus\":{\"type\":\"string\",\"enum\":[\"sweet_spot\",\"contact_height\",\"late_fade\",\"topspin\",\"slice\",\"serve\",\"consistency\"],\"description\":\"sweet_spot: hit the middle; contact_height: hits near the tip or throat; late_fade: tired late in sessions; topspin; slice; serve; consistency\"},\"stroke\":{\"type\":\"string\",\"enum\":[\"all\",\"forehand\",\"backhand\",\"serve\",\"volley\"],\"description\":\"Which stroke to practise; all if not said\"}},\"required\":[\"focus\",\"stroke\"]}}]"
}

/// The coach model file (ADR 0011).
public enum CoachModelPin {
    public static let name = "LFM2.5-1.2B-Instruct (QAD Q4_0)"
    public static let repo = "LiquidAI/LFM2.5-1.2B-Instruct-GGUF"
    public static let file = "LFM2.5-1.2B-Instruct-QAD-Q4_0.gguf"
    public static let url = "https://huggingface.co/LiquidAI/LFM2.5-1.2B-Instruct-GGUF/resolve/main/LFM2.5-1.2B-Instruct-QAD-Q4_0.gguf"
    public static let sha256 = "bb741ebb106d543e9de114b843a3d3d73d51c74b5801e69da2abde821a0cb3e1"
    public static let license = "LFM Open License v1.0"
    public static let bytes: Int64 = 695755488
    public static let temperature: Float = 0.1
    public static let topK: Int32 = 50
    public static let repeatPenalty: Float = 1.05
    public static let context: UInt32 = 4096
}

public enum ToolStroke: String, CaseIterable, Sendable {
    case all = "all"
    case forehand = "forehand"
    case backhand = "backhand"
    case serve = "serve"
    case volley = "volley"
}

public enum ToolPeriod: String, CaseIterable, Sendable {
    case week = "week"
    case month = "month"
}

public enum ToolFocus: String, CaseIterable, Sendable {
    case sweetSpot = "sweet_spot"
    case contactHeight = "contact_height"
    case lateFade = "late_fade"
    case topspin = "topspin"
    case slice = "slice"
    case serve = "serve"
    case consistency = "consistency"
}

/// A tool call the model asked for, with its arguments checked against the schema.
public enum ToolCall: Equatable, Sendable {
    case strokeLab(stroke: ToolStroke)
    case lastShot
    case sessionSummary
    case comparePeriods(stroke: ToolStroke, period: ToolPeriod)
    case diagnose(stroke: ToolStroke)
    case makeDrill(focus: ToolFocus, stroke: ToolStroke)

    public var name: String {
        switch self {
        case .strokeLab: "stroke_lab"
        case .lastShot: "last_shot"
        case .sessionSummary: "session_summary"
        case .comparePeriods: "compare_periods"
        case .diagnose: "diagnose"
        case .makeDrill: "make_drill"
        }
    }

    /// The placeholders this tool's result offers the model.
    public var facts: [String] {
        switch self {
        case .strokeLab: ["shots", "sweet_pct", "along_cm", "along_dir", "across_cm", "across_dir", "ball_speed", "spin_rpm", "top_spin_type", "fade_pct", "fade_after_shot"]
        case .lastShot: ["stroke", "spin_type", "ball_speed", "along_cm", "along_dir", "across_cm", "across_dir"]
        case .sessionSummary: ["title", "shots", "minutes", "swing_speed", "ball_speed", "top_stroke"]
        case .comparePeriods: ["period", "direction", "ball_speed", "ball_change", "spin_rpm", "spin_change", "sweet_pct"]
        case .diagnose: ["advice", "target", "measured", "steps", "progress", "shots", "sweet_pct", "along_cm", "along_dir", "across_cm", "across_dir", "spin_rpm", "flat_pct", "fade_pct", "fade_after_shot", "ball_change", "spread_pct", "target_change", "target_goal", "gap1_by", "gap2_by", "prev_value", "now_value"]
        case .makeDrill: ["drill_title", "reps", "sets", "rest_s", "target"]
        }
    }

    /// What each fact means, as the model is told.
    public var factAbout: [String: String] {
        switch self {
        case .strokeLab: ["shots": "number of shots", "sweet_pct": "share of shots on the sweet spot", "along_cm": "how far from the sweet spot the average hit is, along the racket", "along_dir": "which way along the racket: toward the tip or the throat", "across_cm": "how far from the centre line the average hit is", "across_dir": "which side of centre", "ball_speed": "average ball speed", "spin_rpm": "average ball spin", "top_spin_type": "the most common spin type", "fade_pct": "how much swing speed drops late in a session", "fade_after_shot": "the shot number after which swing speed drops"]
        case .lastShot: ["stroke": "the stroke", "spin_type": "the spin type", "ball_speed": "the ball speed", "along_cm": "how far from the sweet spot it hit, along the racket", "along_dir": "toward the tip or the throat", "across_cm": "how far from the centre line it hit", "across_dir": "which side of centre"]
        case .sessionSummary: ["title": "the session name", "shots": "number of shots in the session", "minutes": "how long the session lasted", "swing_speed": "average racket swing speed", "ball_speed": "average ball speed", "top_stroke": "the stroke hit most"]
        case .comparePeriods: ["period": "this week or this month", "direction": "better, worse or about the same, by ball speed", "ball_speed": "average ball speed this period", "ball_change": "change in ball speed from the period before", "spin_rpm": "average spin this period", "spin_change": "change in spin from the period before", "sweet_pct": "share of shots on the sweet spot this period"]
        case .diagnose: ["advice": "the main issue, from the tip library; say it in your own words and keep every {placeholder} exactly as written", "target": "the exact change to aim for; keep every {placeholder} exactly as written", "measured": "what the racket measured when the best and worst shots are compared; only say this as 'your data shows', keep every {placeholder}", "steps": "the coached steps to try; give them as 'try this', do not add or change steps, keep every {placeholder}", "progress": "how this has moved since the last check; keep every {placeholder} exactly as written", "shots": "number of shots looked at", "sweet_pct": "share of shots on the sweet spot", "along_cm": "how far from the sweet spot the average hit is, along the racket", "along_dir": "toward the tip or the throat", "across_cm": "how far from the centre line the average hit is", "across_dir": "which side of centre", "spin_rpm": "average ball spin", "flat_pct": "share of shots with no spin", "fade_pct": "how much swing speed drops late in a session", "fade_after_shot": "the shot number after which swing speed drops", "ball_change": "how much the average ball speed moved from the period before", "spread_pct": "how much ball speed varies from shot to shot", "target_change": "how much to change to reach the target", "target_goal": "the goal value to reach", "gap1_by": "the size of the first gap between best and worst shots", "gap2_by": "the size of the second gap between best and worst shots", "prev_value": "the value at the last check", "now_value": "the value now"]
        case .makeDrill: ["drill_title": "the drill's name", "reps": "hits per set", "sets": "number of sets", "rest_s": "rest between sets", "target": "the goal of the drill"]
        }
    }

    /// Builds a call from a name and string arguments; nil when the name or any argument is not in the schema.
    public init?(name: String, arguments: [String: String]) {
        switch name {
        case "stroke_lab":
            guard let stroke = arguments["stroke"].flatMap(ToolStroke.init(rawValue:)) else { return nil }
            self = .strokeLab(stroke: stroke)
        case "last_shot":
            self = .lastShot
        case "session_summary":
            self = .sessionSummary
        case "compare_periods":
            guard let stroke = arguments["stroke"].flatMap(ToolStroke.init(rawValue:)) else { return nil }
            guard let period = arguments["period"].flatMap(ToolPeriod.init(rawValue:)) else { return nil }
            self = .comparePeriods(stroke: stroke, period: period)
        case "diagnose":
            guard let stroke = arguments["stroke"].flatMap(ToolStroke.init(rawValue:)) else { return nil }
            self = .diagnose(stroke: stroke)
        case "make_drill":
            guard let focus = arguments["focus"].flatMap(ToolFocus.init(rawValue:)) else { return nil }
            guard let stroke = arguments["stroke"].flatMap(ToolStroke.init(rawValue:)) else { return nil }
            self = .makeDrill(focus: focus, stroke: stroke)
        default:
            return nil
        }
    }
}
