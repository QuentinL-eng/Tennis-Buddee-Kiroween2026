import AgentKit
import Foundation

/// The drill of the day (DC-1). Pure and total: same calendar day, same racket mode, same calendar always
/// give the same drill, for any date — including dates before the reference date. No randomness, no state.
struct DailyChallenge {
    /// The reference date: the first day of November 2026. Provenance: chosen at project start.
    /// MUST NEVER CHANGE: changing it reshuffles every daily pick for every player.
    /// (2026-11-01T00:00:00Z; the pick anchors on its local start of day, see `referenceDay(in:)`.)
    static let referenceDate = Date(timeIntervalSince1970: 1_793_491_200)

    /// How the catalogue is walked per mode, so consecutive days vary the drill's focus instead of stepping
    /// one entry at a time. Provenance: chosen at project start; coprime to that mode's catalogue size
    /// (asserted in DailyChallengeTests). MUST NEVER CHANGE: like the reference date, changing a stride
    /// reshuffles every pick.
    static let strideReal = 11          // coprime to the real catalogue size
    static let strideSimulated = 7     // coprime to the simulated catalogue size

    /// The local start of the reference day in the given calendar (the player's calendar, not UTC — DC-1).
    static func referenceDay(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)) ?? referenceDate
    }

    /// The ordered, filtered catalogue for the given mode (DC-1): `ToolFocus.allCases × ToolStroke.allCases`
    /// in declaration order. In simulated mode `.sweetSpot` and `.nearMiddle` drills are excluded, because
    /// the simulated racket carries no audio and no calibrated hit spot.
    static func catalogue(simulated: Bool) -> [Drill] {
        var out: [Drill] = []
        for focus in ToolFocus.allCases {
            for stroke in ToolStroke.allCases {
                let drill = DrillLibrary.drill(focus: focus, stroke: stroke)
                if simulated, drill.counts == .sweetSpot || drill.counts == .nearMiddle { continue }
                out.append(drill)
            }
        }
        return out
    }

    /// The drill for a given date, filtered for the active mode (DC-1). Total: any date returns a drill from
    /// the filtered catalogue; a clock set before the reference date yields a valid pick via the
    /// non-negative modulo.
    static func drill(for date: Date, simulated: Bool, calendar: Calendar = .current) -> Drill {
        let cat = catalogue(simulated: simulated)
        let n = cat.count
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: referenceDay(in: calendar)),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        let stride = simulated ? strideSimulated : strideReal
        let index = ((days * stride) % n + n) % n
        return cat[index]
    }

    // MARK: Week row (DC-5)

    /// One day's challenge outcome: attempted, and passed or not. The store maps its records to these.
    struct ChallengeDay: Equatable, Sendable {
        let day: Date
        let passed: Bool
    }

    /// The 7-day history row for the share card: (date, symbol) pairs, oldest first, ending on `date`.
    /// Symbol: "⭐" passed, "✓" attempted, "·" no attempt. Every symbol comes from the history passed in.
    static func weekRow(_ history: [ChallengeDay], for date: Date, calendar: Calendar) -> [(Date, String)] {
        let byDay = Dictionary(uniqueKeysWithValues: history.map { (calendar.startOfDay(for: $0.day), $0.passed) })
        var row: [(Date, String)] = []
        var cursor = calendar.startOfDay(for: date)
        var days: [Date] = [cursor]
        for _ in 1..<7 {
            guard let before = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = before
            days.append(before)
        }
        for day in days.reversed() {
            if let passed = byDay[day] {
                row.append((day, passed ? "⭐" : "✓"))
            } else {
                row.append((day, "·"))
            }
        }
        return row
    }
}
