import AgentKit
import Foundation

/// The coach's advice for one stroke as the Insights card shows it (CV-8): the issue, the exact change, what the racket
/// measured, how to do it, and how it moved since the last check. Built from the same tool result the coach reads.
struct Advice: Equatable {
    let tipId: String
    let title: String
    let issue: String
    /// The exact change to aim for. Nil for praise.
    let target: String?
    /// What the best and worst shots differ in, or that the racket data does not explain it. Nil when it was not compared.
    let measured: String?
    /// A body or footwork change, a feel cue and a check: coached, not measured (CV-7).
    let steps: [String]
    let progress: String?
    let drillFocus: ToolFocus
    let stroke: ToolStroke
    let isIssue: Bool

    /// What "Make drill" asks the coach, in words every level can say.
    var drillQuestion: String {
        let what: String = switch drillFocus {
        case .sweetSpot: "hitting the middle of the strings"
        case .contactHeight: "hitting nearer the middle of the strings"
        case .lateFade: "keeping my swing speed up late in sessions"
        case .topspin: "more spin"
        case .slice: "my slice"
        case .serve: "my serve"
        case .consistency: "more consistency"
        }
        return "Make me a drill for \(what)" + (stroke == .all || drillFocus == .serve ? "." : " on my \(stroke.rawValue).")
    }
}
