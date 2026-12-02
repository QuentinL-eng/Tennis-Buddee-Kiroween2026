import Foundation

/// What one stored session adds up to, with nothing the personal bests don't need (DR-6).
struct SessionFact: Equatable, Sendable {
    let date: Date
    let durationSeconds: Double
    let shots: Int
    /// Shots the racket gave a sweet-spot verdict for, and how many of those were on the sweet spot.
    let sweetJudged: Int
    let sweetHits: Int
}

/// Longest session, best sweet-spot rate and day streaks, computed from stored sessions only (DR-6).
struct PersonalBests: Equatable, Sendable {
    struct Longest: Equatable, Sendable {
        let seconds: Double
        let date: Date
    }

    struct BestSweet: Equatable, Sendable {
        /// 0...1.
        let rate: Double
        let judged: Int
        let date: Date
    }

    /// A session needs this many sweet-spot verdicts to count for the best rate, so one lucky hit is not a record.
    /// Unit: shots. Provenance: assumed (no player data yet).
    static let minJudgedShots = 10

    let longestSession: Longest?
    let bestSweetRate: BestSweet?
    /// Consecutive days with a session, ending today, or yesterday if today has none yet.
    let currentStreak: Int
    let longestStreak: Int

    var isEmpty: Bool { longestSession == nil && bestSweetRate == nil && longestStreak == 0 }

    static func compute(_ facts: [SessionFact], now: Date, calendar: Calendar) -> PersonalBests {
        let real = facts.filter { $0.shots > 0 }
        let longest = real.max { ($0.durationSeconds, $0.date) < ($1.durationSeconds, $1.date) }
            .flatMap { $0.durationSeconds > 0 ? Longest(seconds: $0.durationSeconds, date: $0.date) : nil }
        let best = real.filter { $0.sweetJudged >= minJudgedShots }
            .map { BestSweet(rate: Double($0.sweetHits) / Double($0.sweetJudged), judged: $0.sweetJudged, date: $0.date) }
            .max { ($0.rate, $0.date) < ($1.rate, $1.date) }
        let days = Set(real.map { calendar.startOfDay(for: $0.date) })
        return PersonalBests(longestSession: longest, bestSweetRate: best,
                             currentStreak: currentStreak(days, now: now, calendar: calendar),
                             longestStreak: longestStreak(days, calendar: calendar))
    }

    private static func longestStreak(_ days: Set<Date>, calendar: Calendar) -> Int {
        DayRuns.longest(days, calendar: calendar)
    }

    private static func currentStreak(_ days: Set<Date>, now: Date, calendar: Calendar) -> Int {
        DayRuns.current(days, today: calendar.startOfDay(for: now), calendar: calendar)
    }
}

/// Consecutive-day runs over a set of start-of-day dates: shared by session streaks (DR-6) and challenge
/// streaks (DC-3c). "Current" counts a run ending today, or yesterday when today is not in the set.
enum DayRuns {
    /// Consecutive days ending today — or yesterday when today is absent, so a day-0 gap does not reset
    /// the run. Never negative.
    static func current(_ days: Set<Date>, today: Date, calendar: Calendar) -> Int {
        var cursor = today
        if !days.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today), days.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var length = 0
        while days.contains(cursor) {
            length += 1
            guard let before = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = before
        }
        return length
    }

    static func longest(_ days: Set<Date>, calendar: Calendar) -> Int {
        var best = 0
        for day in days {
            if let before = calendar.date(byAdding: .day, value: -1, to: day), days.contains(before) { continue }
            var length = 1
            var next = day
            while let n = calendar.date(byAdding: .day, value: 1, to: next), days.contains(n) {
                length += 1
                next = n
            }
            best = max(best, length)
        }
        return best
    }
}
