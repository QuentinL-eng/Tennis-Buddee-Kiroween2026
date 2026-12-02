# Daily Challenge: requirements
Status: DRAFT — stop here and review before building anything.

Goal: turn practice into a daily game, like Wordle or Strava for tennis. Every player gets the same drill each
day. Completing it extends a streak. Everything runs offline with no backend.

Builds on: `DrillLibrary`, `DrillRun`, `DrillResult`, `PersonalBests`, `BestsStore`, `SessionStore`,
`RecapCardView`, `RecapImage` (all from the `drills-and-recap` spec). No new external dependencies.

## DC-1 Drill of the Day

THE APP SHALL pick today's drill from `DrillLibrary` using the number of days elapsed since a fixed reference
date in the player's local calendar (not UTC), stepping through the filtered catalogue with a fixed stride that
is coprime to the catalogue's size, so consecutive days vary the drill's focus instead of walking the catalogue
one entry at a time. The index is computed with a non-negative modulo — `((days * stride) % n + n) % n` — so a
device clock set before the reference date still yields a valid pick. The reference date and the stride are
named constants with provenance "chosen at project start".

The catalogue is filtered for the active racket mode: when the simulated racket is active, drills whose
`counts` rule is `.sweetSpot` or `.nearMiddle` are excluded, because the simulated racket carries no audio and
no calibrated hit spot. The filtered catalogue is computed once per call; its order is fixed
(`ToolFocus.allCases × ToolStroke.allCases` in declaration order, with excluded drills removed). Using the
filtered count as the modulus means the daily pick is always a drill the current racket can measure.

The pick function is a pure, named, testable function: `DailyChallenge.drill(for date: Date, simulated: Bool,
calendar: Calendar) -> Drill`. It never writes a number, takes no randomness, and is total: any date, including
dates before the reference date, returns a drill from the filtered catalogue.

The player's own drill-target setting (DR-2) DOES NOT apply to the challenge; the challenge always uses the
drill library's own target (`reps × sets`).

## DC-2 Home card

THE APP SHALL show a "Drill of the Day" card on the Home screen, above "This week". The card shows:
- The drill name (e.g. "Sweet spot forehands").
- The target description (e.g. "30 forehands on the sweet spot").
- A **Start** button that starts the drill through the existing `DrillRun` flow (3-second countdown, sets, rest
  between sets, skip rest) and navigates to the Live screen. When a session is already running, Start SHALL be
  disabled with the hint "Finish your current session first".
- "Done ✓" in place of the Start button when today's challenge has a recorded attempt with real data.
- "🔥 N-day streak" if the current streak is 1 or more.
- "Streak at risk — play today" if the streak is above 0 and today has no recorded attempt yet.
- "Simulated racket" label when the active racket is the simulated one.

The card MUST NOT invent a number. Every number on it comes from stored results.

For UI tests and the demo video only, the `-uitest-daily` launch flag MAY shorten the challenge target (few
counted hits to finish). Outside that flag the challenge always uses the drill library's own target, with no
other override.

## DC-3 Challenge result and streak

**DC-3a Recording an attempt.** An attempt is recorded when a drill started from the Drill of the Day card
ends with a result that is not "no data". The date recorded is the calendar day the attempt was started (not
when it ended). One record is kept per calendar day per racket mode, holding the **best** attempt of that day:
a passing attempt replaces a not-passed one; a not-passed attempt never replaces a pass. Retrying after a fail
can therefore turn the day into a ⭐.

**DC-3b "No data" is neutral.** A "no data" result (sweet-spot or near-middle drill where the racket gave no
verdicts) does not record an attempt. The player can retry the same day if they switch to a drill-eligible
mode, or the next day's drill may be a different one. The card shows "No data — racket had no audio" for the
duration of the session, then resets to "Start" so the player can try again.

**DC-3c Streak.** The streak counts consecutive calendar days ending today (or yesterday if today has no
attempt) on which the player completed a qualifying attempt, regardless of pass or fail. A single day with no
attempt resets the streak to 0. The streak is never negative. A "⭐" badge on the 7-day row marks days the
player passed; a "✓" marks days they completed but did not pass; a "·" marks days with no attempt.

**DC-3d Stars and total.** Each passed attempt adds one ⭐ to that day's record and increments the
`challengesPassed` total for that racket mode. `challengesPassed` counts distinct calendar days with a
passing result, not number of attempts.

**DC-3e Separation.** Simulated-racket and real-racket results SHALL NOT be mixed. The streak and totals shown
match the racket mode currently active.

## DC-4 Personal bests (Insights)

THE APP SHALL show on Insights under "Personal bests" (alongside DR-6 rows):
- Longest challenge streak (all time, current racket mode).
- Total challenges passed (count of distinct days with a ⭐, current racket mode).

Current streak stays on the Home card only. With no challenge history these rows SHALL show nothing.

## DC-5 Challenge share card

AFTER a challenge attempt ends (any result that was recorded — pass or fail, not "no data"), THE APP SHALL
offer a shareable image via the system share sheet. For a challenge run, this card REPLACES the ordinary drill
result card on Live: the player sees, in order, (1) the challenge share card (which carries the result line
"Passed 30/30" / "Not passed 18/30" itself), and (2) after tapping Finish, the session recap card as usual. The
plain `DrillResult` card never appears for a challenge run. The image is a `ChallengeShareCard` view, separate
from `RecapCardView`, but sharing extracted design components:
- `CardBackground` (green gradient + Tennis Buddee logo + header row) — extracted from `RecapCardView`.
- `CardImageRenderer` (wraps `ImageRenderer`, scale 3, returns `CGImage`) — extracted helper.
- `ShareButton` (system share sheet trigger) — extracted helper.

The card body shows:
- "DRILL OF THE DAY" eyebrow label and the drill name.
- Result line: "Passed 30/30", "Not passed 18/30".
- 7-day row: ⭐ (passed) / ✓ (attempted) / · (no attempt), from oldest to newest, today last.
- "🔥 N-day streak" or "Streak reset" (never a negative number, never a placeholder).
- The date (e.g. "Monday, November 30").
- "Simulated racket" label when applicable.

A field with no data is left off, not shown as 0. The language model plays no part in this card.

## DC-6 Simulator compatibility

All features MUST work fully with the simulated racket and no physical hardware. Sweet-spot and near-middle
drills are excluded from the daily pick when in simulated mode (DC-1), so the simulator will never produce a
"no data" result for the daily challenge in normal use.

## Testing

**Unit tests:**
- Same date, same `simulated` flag, same calendar → always the same drill.
- Different dates → different drills (spot-check: no two consecutive days in the first 365-day cycle collide).
- A date before the reference date (negative days) → a valid drill from the filtered catalogue, via the
  non-negative modulo.
- Filtered catalogue (simulated mode) contains no `.sweetSpot` or `.nearMiddle` drills.
- The stride is coprime to each mode's catalogue size (asserted in tests, since the sizes are build-time
  constants).
- Streak is never negative.
- A day's record keeps the best attempt: a pass replaces a fail; a fail never replaces a pass; a retry after a
  fail can turn the day into a ⭐.
- Skipping a calendar day resets the streak to 0 — except a day-0 gap (today, not yet attempted), which leaves
  the streak counting from yesterday.
- 5-day streak ending yesterday with no attempt today → streak 5 and the Home card shows "Streak at risk —
  play today".
- "No data" does not record an attempt; retrying the same day can still record one.
- Empty history → streak 0, longest 0, total 0.

**Property tests:**
- For every integer in 0..<365, `DailyChallenge.drill(for:simulated:calendar:)` returns a drill that is in
  the filtered catalogue for that mode.
- Streak for N consecutive attempt days is N.
- Streak with a gap at day k (counting from today): k == 0 (today not yet attempted) leaves the streak
  counting from yesterday; k >= 1 resets the streak to 0.

**UI test (simulator, simulated racket):**
- App launches with the `-uitest-daily` flag which pre-seeds today's challenge as incomplete and shortens the
  challenge target so the test finishes in seconds (the short target exists only under this flag).
- Home card shows the drill name and a Start button; with a session already running, Start is disabled with
  "Finish your current session first".
- Tapping Start opens Live; complete the drill (use `simulateSwing`).
- Assert the Home card shows "Done ✓" after finishing.
- Assert the challenge share card appears with a Share button, and that the ordinary drill result card did not
  appear for the challenge run.

## Future work (out of scope for this spec)
- Leaderboard: how many friends passed today's drill.
- Friends and social features (Supabase, Sign in with Apple).
- Watch card for the daily challenge.
- Push notification: "Today's drill is ready".
- Achievements beyond streaks.
