import Foundation
import Observation

/// Personal bests from stored sessions (DR-6). Real and simulated-racket sessions are never mixed: the bests
/// shown match the racket mode the player is in, and the screen says when they come from the simulated racket.
@MainActor @Observable
final class BestsStore {
    private(set) var bests = PersonalBests(longestSession: nil, bestSweetRate: nil, currentStreak: 0, longestStreak: 0)
    private(set) var simulated = false
    @ObservationIgnored private let persistence: Persistence

    init(persistence: Persistence) { self.persistence = persistence }

    func reload(simulated: Bool, now: Date = Date(), calendar: Calendar = .current) {
        self.simulated = simulated
        let facts = persistence.sessions().filter { $0.simulated == simulated }.map { s -> SessionFact in
            let shots = s.shots ?? []
            let judged = shots.filter(\.sweetAvailable)
            let summary = HistoryStore.summary(s)
            return SessionFact(date: s.startedAt, durationSeconds: summary.durationSeconds, shots: shots.count,
                               sweetJudged: judged.count, sweetHits: judged.filter(\.isSweet).count)
        }
        bests = PersonalBests.compute(facts, now: now, calendar: calendar)
    }
}
