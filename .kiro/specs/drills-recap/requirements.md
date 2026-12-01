# Drill results, recap card, personal bests: requirements
DRAFT, waiting for approval. Nothing is built from this until it is approved.
Goal: finish what the coach drills (CO-8) start, and give a player something to keep and share. Builds on
`Drill`, `DrillLibrary` and `SessionStore.drillCount` (already on this branch). The leaderboard is a separate spec
(`drills-social`, not written yet); this spec adds nothing that needs an account or a server.

## Drill result
**DR-1 Result**
WHEN a drill ends, THE APP SHALL show one of: passed, not passed, or "no data". Passed means the counted hits
reached the target. "No data" means the drill counts sweet-spot hits and no shot of the drill's stroke had sweet-spot
data (`isSweet == nil`); the app SHALL NOT report that as a failure.

**DR-2 Player target**
THE APP SHALL let the player set the drill target (number of counted hits) in `SettingsStore`. Until the player sets
one, the library value (`reps * sets`) applies and is labelled "default". No other target value is invented.

**DR-3 Countdown**
WHEN a drill starts, THE APP SHALL run a 3-second countdown before hits count. Hits during the countdown SHALL be
saved but not counted toward the drill. The countdown length is a named constant with provenance "assumed".

**DR-4 Rest between sets**
WHEN a set's reps are complete, THE APP SHALL show the drill's `restSeconds` countdown, then continue. Skip SHALL end
the rest early.

## Recap card
**DR-5 Recap image**
WHEN a session finishes, THE APP SHALL offer a recap image with hit count, duration (paused time excluded) and the
swing-film still of the fastest analysed swing (there is no per-hit score), shared through the system share sheet. It SHALL work offline with no
account. A field with no data SHALL be left off the card, not shown as 0.

## Personal bests
**DR-6 Bests**
THE APP SHALL show on Insights, from stored sessions only: the longest session, the best sweet-spot rate, and the
current and longest streak of days with a session. A session counts for the best rate only with at least
`PersonalBests.minJudgedShots` (10, assumed) sweet-spot verdicts, so one lucky hit is not a record. Simulated-racket
and real-racket sessions SHALL NOT be mixed: the bests match the racket mode in use, and say "Simulated racket" when
they come from it. Session length is start to end (paused time is not stored). With no sessions it SHALL show nothing.

## Out of scope here
Leaderboards, accounts, Supabase, Watch drill screen (follow-up), any number written by the language model.
