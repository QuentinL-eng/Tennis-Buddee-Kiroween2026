import AgentKit
import Foundation

/// One drill being played: countdown, active sets, rest between sets, done (DR-3, DR-4).
/// Pure value with the clock passed in, so tests and views read the phase for any moment and nothing ticks.
struct DrillRun: Equatable, Sendable {
    /// Seconds from pressing start to the first counted hit. Unit s, assumed (no data yet on what players want).
    static let countdownSeconds: TimeInterval = 3

    enum Phase: Equatable, Sendable {
        case countdown(remaining: TimeInterval)
        case active
        case rest(remaining: TimeInterval)
        case done
    }

    let drill: Drill
    /// The player's own target (DR-2); nil means the drill's default.
    let customTarget: Int?
    let startsAt: Date
    /// The moment a Drill of the Day run was started, nil for an ordinary drill (DC-3a). Both the flag that
    /// the run is a challenge and the calendar day its attempt counts for: a run started at 23:58 and
    /// finished at 00:02 counts for the start day.
    let challengeDate: Date?
    /// Hits that arrived while the drill was active, counted or not. Hits during countdown and rest are not kept here.
    private(set) var activeShots: [ShotItem] = []
    private(set) var restEndsAt: Date?

    init(drill: Drill, customTarget: Int?, startsAt: Date, challengeDate: Date? = nil) {
        self.drill = drill
        self.customTarget = (customTarget ?? 0) >= 1 ? customTarget : nil
        self.startsAt = startsAt
        self.challengeDate = challengeDate
    }

    var target: Int { customTarget ?? drill.defaultTarget }
    var counted: Int { activeShots.filter(drill.accepts).count }
    var isDone: Bool { counted >= target }

    func phase(at now: Date) -> Phase {
        if isDone { return .done }
        if now < startsAt { return .countdown(remaining: startsAt.timeIntervalSince(now)) }
        if let end = restEndsAt, now < end { return .rest(remaining: end.timeIntervalSince(now)) }
        return .active
    }

    /// Takes a saved shot. It only counts while the drill is active. Returns whether it was taken into the drill.
    @discardableResult
    mutating func record(_ shot: ShotItem, at now: Date) -> Bool {
        guard phase(at: now) == .active else { return false }
        activeShots.append(shot)
        let counted = self.counted
        if drill.accepts(shot), counted < target, drill.reps > 0, counted % drill.reps == 0 {
            restEndsAt = now.addingTimeInterval(TimeInterval(drill.restSeconds))
        }
        return true
    }

    mutating func skipRest() { restEndsAt = nil }

    var result: DrillResult { DrillResult.evaluate(drill: drill, shots: activeShots, target: customTarget) }
}
