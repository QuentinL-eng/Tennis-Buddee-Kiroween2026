# Daily Challenge: design
Status: DRAFT — review together with requirements.md before building.

Paths are under `apple/App/` unless written in full.

## New types

### `DailyChallenge` (pure, no SwiftData)
`apple/App/Sources/Model/DailyChallenge.swift`

```
struct DailyChallenge {
    // The reference date. Provenance: chosen at project start (2026-11-01).
    // MUST NEVER CHANGE: changing it reshuffles every daily pick for every player.
    static let referenceDate: Date  // first day of November 2026 in the Gregorian calendar

    // The ordered, filtered catalogue for the given mode.
    static func catalogue(simulated: Bool) -> [Drill]
    // Drills excluded when simulated: .sweetSpot, .nearMiddle.

    // The drill for a given date, filtered for the active mode (DC-1).
    static func drill(for date: Date, simulated: Bool, calendar: Calendar = .current) -> Drill

    // The 7-day history row for the share card: (date, symbol) pairs, oldest first (DC-5).
    // symbol: "⭐" passed, "✓" attempted, "·" no attempt.
    static func weekRow(_ history: [ChallengeRecord], for date: Date, calendar: Calendar) -> [(Date, String)]
}
```

`catalogue(simulated:)` builds the list once from `ToolFocus.allCases × ToolStroke.allCases` (declaration
order) and filters out entries where the drill's `counts` is `.sweetSpot` or `.nearMiddle` when
`simulated == true`. The result is not cached (the list is small and the filtering is cheap). No global mutable
state.

**Intended consequence:** the simulated and real catalogues have different sizes, so `drill(for:)` can return a
different drill for the same date in each mode. This is by design (DC-1 uses the filtered count as the
modulus, so the pick is always measurable in the active mode), not a bug to fix.

`drill(for:simulated:calendar:)` computes `daysSinceReference` using the calendar's `dateComponents(.day)`,
then returns `catalogue(simulated:)[daysSinceReference % catalogue.count]`.

### `ChallengeRecord` (SwiftData)
`apple/App/Sources/Services/Records.swift` (new `@Model` added to the existing file)

```swift
@Model final class ChallengeRecord {
    var day: Date          // start-of-day in the player's calendar, used as the key
    var simulated: Bool
    var passed: Bool
    var counted: Int       // how many hits the player got
    var target: Int
}
```

One record per calendar day per racket mode. A second attempt on the same day is ignored (DC-3a). "No data"
results are never written (DC-3b).

### `ChallengeStore` (`@MainActor @Observable`)
`apple/App/Sources/Stores/ChallengeStore.swift`

Owns the challenge-related state and computed values. Injected into `AppStores`. Reloads when
`AppStores.refreshDerived()` is called. `InsightsView` reads this store directly for its challenge rows (DC-4);
`BestsStore` is not changed.

```
// In-memory state (reloaded from SwiftData on demand)
var todayRecord: ChallengeRecord?      // today's attempt, nil if none
var streak: Int                        // DC-3c
var longestStreak: Int                 // DC-4
var totalPassed: Int                   // DC-4, challengesPassed
var recentWeek: [(Date, String)]       // 7-day row for the share card (DC-5)
var simulated: Bool                    // which mode these values are for

func reload(simulated: Bool, today: Date, calendar: Calendar)
func recordAttempt(passed: Bool, counted: Int, target: Int, startedAt: Date, simulated: Bool)
// ^ the calendar day is taken from startedAt (the day the challenge was STARTED, not when it ended),
//   so a run started at 23:58 and finished at 00:02 counts for the start day (DC-3a).
//   No-op if a record already exists for that calendar day and mode.
```

Streak and longest-streak computation reuses the algorithm from `PersonalBests`, parameterised on a set of
"qualifying days" (days with any non-no-data attempt for streak; days with passed == true for longest
challenge streak of passed days is not needed — DC-4 only asks for longest streak and total passed).

Actually, per DC-3c, streak = consecutive days with any attempt (pass or fail). So:
- `streak`: consecutive days ending today (or yesterday) with a `ChallengeRecord`.
- `longestStreak`: longest such consecutive run.
- `totalPassed`: count of distinct days where `passed == true`.

### Extracted `RecapCard` components
`apple/App/Sources/Recap/CardComponents.swift`

Three small SwiftUI building blocks extracted from `RecapCardView` so both `RecapCardView` and
`ChallengeShareCard` can use them without duplication:

| Component | What it provides |
|---|---|
| `CardBackground` | The dark green gradient fill + BrandLogo + "Tennis Buddee" title row in `inkOnDark`. Wraps any `Content`. |
| `CardImageRenderer` | `static func render<V: View>(_ view: V, size: CGSize, scale: CGFloat = 3) -> CGImage?` using `ImageRenderer`. |
| `ShareButton` | A `ShareLink` styled to `LimeButtonStyle` that takes a `CGImage` and a title string. |

`RecapCardView` is refactored to use these three. No behaviour changes.

### `ChallengeShareCard`
`apple/App/Sources/Recap/ChallengeShareCard.swift`

A fixed-size `View` using `CardBackground`. Body:

1. Eyebrow: "DRILL OF THE DAY" in `eyebrow` font + `limeOnDark`.
2. Drill name in `sectionTitle` font + `inkOnDark`.
3. Result line: "Passed 30/30" / "Not passed 18/30" in `rowTitle` + `inkOnDark`.
4. 7-day row: seven symbols (⭐ / ✓ / ·) spaced evenly, `inkOnDark`.
5. Streak line: "🔥 N-day streak" or "Streak reset" in `caption` + `limeOnDark`.
6. Date line in `eyebrow` + `inkOnDarkMuted`.
7. "Simulated racket" label when applicable in `caption` + `inkOnDarkMuted`.

Card size: same as `RecapCardView` (360 × 450 pt). Rendered at scale 3 (1080 × 1350 px).

### Home card
`apple/App/Sources/Home/DailyDrillCard.swift`

A new view that `HomeView` slots above "This week". Takes a `ChallengeStore` and a closure for Start.

States:
- **Ready**: drill name, target, Start button, streak pill if streak > 0, "Streak at risk" if applicable.
- **Done**: "Done ✓" badge instead of Start, streak pill.
- **No data**: "No data — racket had no audio", retry hint.

The card reads from `ChallengeStore` and calls `SessionStore.startDrill` + `Router.tab = .live` via the
closure. It does not own state.

## Persistence

`ChallengeRecord` is added to the existing SwiftData container in `Persistence.swift` alongside
`SessionRecord`, `ShotRecord` etc. CloudKit-compatible (all attributes have defaults, no unique constraints).
`Persistence` gets two new methods:

```swift
func challengeRecords(simulated: Bool) -> [ChallengeRecord]
func recordChallenge(day: Date, simulated: Bool, passed: Bool, counted: Int, target: Int) throws
// no-op if a record already exists for that day+simulated pair
```

## Wiring

`AppStores` gains a `challenge: ChallengeStore`. It is reloaded in `refreshDerived()`.

### Starting the challenge
`SessionStore` gains:

```swift
func startDailyChallenge(simulated: Bool, now: Date = Date())
```

It looks up `DailyChallenge.drill(for: now, simulated: simulated)`, starts the session and the drill through the
existing flow, and stamps the run: `DrillRun` gains a `challengeDate: Date?` (nil for ordinary drills) which
`startDailyChallenge` sets to the moment the player pressed Start. This replaces the earlier
`startedAsDailyChallenge` bool: the date carries both the flag (`!= nil`) and the day the attempt counts for
(DC-3a), because a run started at 23:58 and finished at 00:02 must count for the start day.

`endDrill()` keeps the finished run's `challengeDate` alongside `(drill, result)` so it survives into `stop()`.

### Recording the attempt
When a challenge run ends, `SessionStore` hands `(challengeDate, result)` to `ChallengeStore.recordAttempt`,
which derives the calendar day from `challengeDate` — never from the finish time. "No data" results are never
recorded (DC-3b). Only the first qualifying attempt per calendar day and racket mode is written (DC-3a). A
midnight-crossing test pins this: start 23:58, finish 00:02 → the record's `day` is the start day.

### Insights
`InsightsView` reads `stores.challenge` directly for the two new "Personal bests" rows (DC-4):
`longestChallengeStreak` and `totalChallengesPassed`, shown only when non-zero, labelled "Simulated racket"
when that mode is active. `BestsStore` is **not** changed; its DR-6 rows stay exactly as they are.

## Testing

| Test file | Covers |
|---|---|
| `DailyChallengeTests.swift` | pick determinism, filtered catalogue, streak logic, edge cases |
| `ChallengeStoreTests.swift` | recordAttempt idempotent, reload, streak/total computation, **midnight boundary: attempt started 23:58 and finished 00:02 is recorded against the start day** |
| `ChallengeShareCardTests.swift` | card renders at correct size; week row correct symbols |
| UI test in `TapEverythingTests` | `-uitest-daily` flag, Start → Done ✓ → share card |

## What is NOT changing

- `DrillRun` — gains only `challengeDate: Date?`; phases, counting and `DrillResult` are unchanged.
- `DrillResult`, `DrillLibrary` — unchanged.
- `RecapCardView` — refactored to use `CardComponents` but no behaviour change.
- `PersonalBests`, `BestsStore` — unchanged (session streaks from DR-6 stay as-is; the Insights challenge rows
  come from `ChallengeStore` directly).
- Protocol, firmware, core — not touched.
