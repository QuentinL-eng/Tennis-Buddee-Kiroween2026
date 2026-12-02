import Foundation
import Observation

/// The Drill of the Day state: streaks, totals and the 7-day row, from stored challenge records only
/// (DC-3, DC-4, DC-5). Real and simulated rackets never mix (DC-3e). Reloads from SwiftData; no caching
/// beyond the values computed here.
@MainActor @Observable
final class ChallengeStore {
    private(set) var todayRecord: ChallengeRecord?
    private(set) var streak = 0
    private(set) var longestStreak = 0
    private(set) var totalPassed = 0
    private(set) var recentWeek: [(Date, String)] = []
    private(set) var simulated = false
    @ObservationIgnored private let persistence: Persistence

    init(persistence: Persistence) { self.persistence = persistence }

    /// The "yyyy-MM-dd" day key in the player's local calendar (DC-3a). The only place day keys are made.
    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Recomputes everything shown (Home card, share card, Insights) for one racket mode.
    func reload(simulated: Bool, today: Date = Date(), calendar: Calendar = .current) {
        self.simulated = simulated
        let records = persistence.challengeRecords(simulated: simulated)
        let byKey = Dictionary(records.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })

        let todayKey = Self.dayKey(today, calendar: calendar)
        todayRecord = byKey[todayKey]

        // Qualifying days as start-of-day Dates, for the day-run walks (DC-3c).
        var days: Set<Date> = []
        var passedDays: Set<Date> = []
        for r in records {
            guard let day = Self.date(fromKey: r.day, calendar: calendar) else { continue }
            days.insert(day)
            if r.passed { passedDays.insert(day) }
        }
        streak = DayRuns.current(days, today: calendar.startOfDay(for: today), calendar: calendar)
        longestStreak = DayRuns.longest(days, calendar: calendar)
        totalPassed = passedDays.count

        recentWeek = DailyChallenge.weekRow(
            records.compactMap { r in
                Self.date(fromKey: r.day, calendar: calendar).map { DailyChallenge.ChallengeDay(day: $0, passed: r.passed) }
            },
            for: today, calendar: calendar)
    }

    /// Records a finished challenge attempt (DC-3a). The calendar day comes from `startedAt` (the day the
    /// challenge was started, never when it ended), so a run started at 23:58 and finished at 00:02 counts
    /// for the start day. "No data" results are never recorded (DC-3b): callers must not call this for them.
    /// A pass replaces a fail on the same day; a fail never replaces a pass.
    func recordAttempt(passed: Bool, counted: Int, target: Int, startedAt: Date, simulated: Bool,
                       now: Date = Date(), calendar: Calendar = .current) {
        try? persistence.recordChallenge(day: Self.dayKey(startedAt, calendar: calendar), simulated: simulated,
                                         passed: passed, counted: counted, target: target)
        reload(simulated: simulated, today: now, calendar: calendar)
    }

    var longestChallengeStreak: Int { longestStreak }
    var totalChallengesPassed: Int { totalPassed }

    /// "yyyy-MM-dd" back to a start-of-day Date, for the day runs.
    private static func date(fromKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    // Day runs live in PersonalBests' DayRuns (one implementation, shared with DR-6).
}
