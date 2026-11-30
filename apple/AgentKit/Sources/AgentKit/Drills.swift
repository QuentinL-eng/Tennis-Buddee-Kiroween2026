import AgentTools
import Foundation

/// The fixed drill library (CO-4). The model picks a focus and a stroke; every number here is set by code.
public struct Drill: Equatable, Sendable, Identifiable, Codable {
    public enum Counts: String, Equatable, Sendable, Codable {
        /// Every hit of the stroke counts.
        case anyHit
        /// Only hits the racket heard on the sweet spot count.
        case sweetSpot
        /// Only hits the racket typed as topspin count.
        case topspin
        /// Only hits the racket typed as slice count.
        case slice
        /// Only hits within `TipLibrary.nearMiddleCm` of the sweet spot count (the measured hit spot, CV-9).
        case nearMiddle
    }

    public var id: String { focus + "." + stroke }
    public let focus: String
    /// Stroke raw value as stored (0 forehand ... 3 volley), nil for any stroke.
    public let strokeRaw: Int?
    public let stroke: String
    public let title: String
    public let steps: [String]
    public let reps: Int
    public let sets: Int
    public let restSeconds: Int
    public let counts: Counts

    /// "30 forehands on the sweet spot".
    public var target: String {
        let what = strokeRaw == nil ? "shots" : stroke + "s"
        switch counts {
        case .anyHit: return "\(reps * sets) \(what)"
        case .sweetSpot: return "\(reps * sets) \(what) on the sweet spot"
        case .topspin: return "\(reps * sets) topspin \(what)"
        case .slice: return "\(reps * sets) slice \(what)"
        case .nearMiddle: return "\(reps * sets) \(what) near the middle"
        }
    }

    public var facts: [String: String] {
        ["drill_title": title, "reps": "\(reps)", "sets": "\(sets)", "rest_s": "\(restSeconds)", "target": target]
    }
}

public enum DrillLibrary {
    /// Every drill the library makes (each focus with each stroke) as JSON, for the dataset generator, which must
    /// say exactly what the app says. `agent/dataset/drills.json` is this output; a test keeps it fresh.
    public static func catalogJSON() throws -> Data {
        var rows: [[String: Any]] = []
        for f in ToolFocus.allCases {
            for s in ToolStroke.allCases {
                let d = drill(focus: f, stroke: s)
                rows.append(["focus": f.rawValue, "stroke": s.rawValue, "title": d.title, "reps": d.reps, "sets": d.sets,
                             "rest_s": d.restSeconds, "target": d.target,
                             "title_new": TermGuard.simplify(d.title, level: .new),
                             "target_new": TermGuard.simplify(d.target, level: .new)])
            }
        }
        return try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
    }

    public static func drill(focus: ToolFocus, stroke: ToolStroke) -> Drill {
        let strokeRaw: Int? = switch stroke {
        case .all: nil
        case .forehand: 0
        case .backhand: 1
        case .serve: 2
        case .volley: 3
        }
        let name = stroke == .all ? "shot" : stroke.rawValue
        func make(_ title: String, _ steps: [String], reps: Int, sets: Int, rest: Int, counts: Drill.Counts,
                  strokeOverride: (Int?, String)? = nil) -> Drill {
            Drill(focus: focus.rawValue, strokeRaw: strokeOverride?.0 ?? strokeRaw, stroke: strokeOverride?.1 ?? name,
                  title: title, steps: steps, reps: reps, sets: sets, restSeconds: rest, counts: counts)
        }
        switch focus {
        case .sweetSpot:
            return make("Sweet spot \(name)s", [
                "Stand at the baseline and rally at half pace.",
                "Watch the ball onto the strings and hold your finish.",
                "Only hits on the sweet spot count.",
            ], reps: 10, sets: 3, rest: 60, counts: .sweetSpot)
        case .contactHeight:
            return make("Meet it in the middle", [
                "Feed or rally at an easy pace.",
                "Take the ball a little earlier, in front of you.",
                "Aim for the centre of the strings, not the tip.",
                "Only hits that land near the middle count.",
            ], reps: 10, sets: 3, rest: 45, counts: .nearMiddle)
        case .lateFade:
            return make("Sharp to the end", [
                "Hit short sets at full speed.",
                "Rest fully between sets so the last hit is as fast as the first.",
            ], reps: 8, sets: 4, rest: 90, counts: .anyHit)
        case .topspin:
            return make("Brush up on the \(name)", [
                "Start low and finish high over your shoulder.",
                "Let the ball dip into the court.",
                "Only topspin hits count.",
            ], reps: 10, sets: 3, rest: 45, counts: .topspin)
        case .slice:
            return make("Knife the \(name)", [
                "Start high and cut under the ball.",
                "Keep the face a little open and the ball low.",
                "Only slice hits count.",
            ], reps: 10, sets: 3, rest: 45, counts: .slice)
        case .serve:
            return make("Serve rhythm", [
                "Same toss every time, out in front.",
                "Reach up and hit at the top.",
            ], reps: 10, sets: 3, rest: 60, counts: .anyHit, strokeOverride: (2, "serve"))
        case .consistency:
            return make("Steady \(name)s", [
                "Rally at a pace you can hold.",
                "Same swing every time. Count every clean hit.",
            ], reps: 15, sets: 2, rest: 60, counts: .anyHit)
        }
    }
}
