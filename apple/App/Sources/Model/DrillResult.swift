import AgentKit
import Foundation

// What a drill's hits add up to (DR-1, DR-2). Pure functions on shot values, so tests need no store.

extension Drill {
    /// Whether this shot counts toward the drill (the stroke matches and the drill's rule holds).
    func accepts(_ shot: ShotItem) -> Bool {
        if !isStroke(shot) { return false }
        switch counts {
        case .anyHit: return true
        case .sweetSpot: return shot.isSweet == true
        case .topspin: return shot.spin == "Topspin"
        case .slice: return shot.spin == "Slice"
        case .nearMiddle:
            return shot.analysed && (shot.impactAlong * shot.impactAlong + shot.impactAcross * shot.impactAcross).squareRoot()
                <= TipLibrary.nearMiddleCm / 100
        }
    }

    /// True when the shot is of the drill's stroke (any shot when the drill has no stroke).
    func isStroke(_ shot: ShotItem) -> Bool {
        guard let raw = strokeRaw else { return true }
        return shot.stroke == ["Forehand", "Backhand", "Serve", "Volley"][raw]
    }

    /// The drill's own target: every rep of every set.
    var defaultTarget: Int { reps * sets }
}

struct DrillResult: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case passed
        case notPassed
        /// A sweet-spot drill where the racket gave no sweet-spot verdict for any shot of the drill's stroke,
        /// so the drill cannot be judged (honest data: this is not a fail).
        case noData
    }

    let outcome: Outcome
    let counted: Int
    let target: Int
    /// True when the player set the target; false when it is the drill's default.
    let targetIsCustom: Bool

    /// `target` is the player's own setting (DR-2); nil uses the drill's default. A target below 1 is ignored.
    static func evaluate(drill: Drill, shots: [ShotItem], target: Int?) -> DrillResult {
        let goal = (target ?? 0) >= 1 ? target! : drill.defaultTarget
        let custom = (target ?? 0) >= 1
        let counted = shots.filter { drill.accepts($0) }.count
        if counted >= goal {
            return DrillResult(outcome: .passed, counted: counted, target: goal, targetIsCustom: custom)
        }
        if drill.counts == .sweetSpot {
            let ofStroke = shots.filter(drill.isStroke)
            if !ofStroke.isEmpty, ofStroke.allSatisfy({ $0.isSweet == nil }) {
                return DrillResult(outcome: .noData, counted: counted, target: goal, targetIsCustom: custom)
            }
        }
        return DrillResult(outcome: .notPassed, counted: counted, target: goal, targetIsCustom: custom)
    }
}
