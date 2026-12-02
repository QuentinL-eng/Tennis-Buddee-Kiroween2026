# Daily Challenge: tasks
Commands: `make app-test`, `make app-uitest`, `make deps-check`. Each task ships with its test and ends
runnable in the simulator. Status: TO DO — build only after the spec is approved.
- [ ] 1. `DailyChallenge` pure type: `referenceDate` (with the never-change comment), `catalogue(simulated:)`
      (`.sweetSpot` / `.nearMiddle` excluded when simulated), `drill(for:simulated:calendar:)`,
      `weekRow(_:for:calendar:)`. _DC-1._ Test: same date → same drill; no `.sweetSpot` / `.nearMiddle` entry in
      the simulated catalogue; for every day offset in `0..<365` the pick is inside the filtered catalogue
      (property test); sim and real can differ on the same date and both are valid picks.
- [ ] 2. `DrillRun.challengeDate: Date?` and `SessionStore.startDailyChallenge(simulated:now:)`. _DC-1, DC-3a._
      Test: `startDailyChallenge` picks the expected drill for `now` and stamps `challengeDate == now`; a plain
      `startDrill` leaves `challengeDate == nil`.
- [ ] 3. `ChallengeRecord` model + `Persistence.challengeRecords` / `recordChallenge`. _DC-3a, DC-3d, DC-3e._
      Test: one record per day+mode (second write is a no-op); sim and real records are kept apart; records are
      never written for a "no data" result.
- [ ] 4. `ChallengeStore`: `reload`, `recordAttempt(passed:counted:target:startedAt:simulated:)`, streak /
      longest / totalPassed. _DC-3b to DC-3e._ Test: streak never negative; gap day resets to 0; N consecutive
      days → streak N; "no data" does not record, a retry the same day can; empty history → 0/0/0; **midnight
      boundary: attempt started 23:58, finished 00:02, recorded against the start day**; second attempt the same
      day ignored.
- [ ] 5. `AppStores` wiring: `challenge` store, reload in `refreshDerived()`, `SessionStore` →
      `ChallengeStore.recordAttempt` on a challenge run ending with data. _DC-3a._ Test: end-to-end store test —
      `startDailyChallenge`, feed shots, end → exactly one `ChallengeRecord` with the right day and outcome.
- [ ] 6. Extract `CardBackground`, `CardImageRenderer`, `ShareButton` into `apple/App/Sources/Recap/CardComponents.swift`
      and refactor `RecapCardView` onto them. _DC-5._ Test: existing recap card render test still passes,
      unchanged (no behaviour change).
- [ ] 7. `DailyDrillCard` on Home, above "This week": ready / done / no-data / streak-at-risk states, Start
      through `startDailyChallenge`. _DC-2._ Test: UI test `-uitest-daily` — card shows drill name and Start;
      Start opens Live; complete the drill via `simulateSwing`; Home card shows "Done ✓".
- [ ] 8. `ChallengeShareCard` + share sheet after a recorded attempt. _DC-5._ Test: render test — card size
      360 × 450 pt, week row shows ⭐ / ✓ / · oldest-first, streak line, no number invented; UI test asserts the
      Share button appears after the challenge finishes.
- [ ] 9. Insights rows "Longest challenge streak" and "Total challenges passed", read from `ChallengeStore`
      (not `BestsStore`). _DC-4._ Test: store test for non-zero values; UI test that the rows appear with seeded
      history and show nothing with none.
