# App (Phase 2): tasks

Approved by Quentin on 2026-11-16. Commands: `make swift-test`, `make app-build`, `make app-test`, `make app-uitest`,
`make app-install DEVICE=<udid>`.

- [x] 0. Commit Phase 1 work on `kiro-workflow`, merge `origin/main` (Home screen).
- [x] 1. App project: `apple/App/project.yml` (xcodegen), app entry, `make app-build`. Test: build passes, no warnings.
- [x] 2. RacketKit: `RacketLink`, `ShotAssembler`, `ShotDelivery`. Test: `DeliveryTests` (clean shot acked once, lost
      chunks re-requested, failed save not acked and resent, resend of a saved shot re-acked not duplicated) (APP-11).
- [x] 3. `SimulatedRacketLink` replaying fixture windows through core, speaking only generated packets. Test:
      `FixtureAnalysisTests` (stroke, spin and swing speed equal `fixtures/indoor_fh_8.shots.golden.txt`) (APP-3, APP-8).
- [x] 4. Persistence (SwiftData) + `SettingsStore`. Test: `StoreTests` on in-memory storage (APP-16).
- [x] 5. Tab shell, router, Home wired to stores. Test: `StoreTests.homeButtonsRoute`, UI `testHomeButtons` (APP-1, APP-4, APP-5).
- [x] 6. Racket tab: connect, disconnect, forget, status, still calibration, tap test, crash log, reboot. Test:
      `RawModeTests`, UI `testRacketTools` (APP-6, APP-7). BLE path still needs the bench walk (task 12).
- [x] 7. Live + History + shot detail with swing film. Test: `StoreTests.simulatedSwingIsSavedAndShownEverywhere`,
      UI `testStartSessionSwingAndOpenShot` (APP-10, APP-12).
- [x] 8. Match + Players + spoken score + tap gestures. Test: `ScoreTests`, `StoreTests.matchByTapsAndSave`,
      UI `testMatchFlow` (APP-13, APP-14).
- [x] 9. Insights. Test: `StoreTests` (APP-15).
- [x] 10. Recorder with manifest. Test: `RawModeTests.recordingHasManifestAndReplayableBytes`, UI `testRacketTools` (APP-17).
- [ ] 10b. OTA firmware update (APP-9). BLOCKED: protocol v2 has no OTA message and the firmware has no BLE OTA
      receiver. Needs a protocol + firmware spec change first; until then no Install button is shown (APP-2 holds).
- [x] 11. "Tap everything" UI test on every screen (APP-2): `TapEverythingTests`, 4 tests, iPhone simulator.
- [ ] 12. Install on Quentin's iPhone; bench walk with the real racket (Quentin runs it).

## Changes from the requirements, found while building
- "Calibrate taps" (old app: teach tap sides) became "Test taps": the firmware reports tap gestures, it has no
  per-side teaching. Match uses 1 tap = my point, 2 = their point, 3 = undo.
- Sweet spot shows "no audio" for simulated shots: fixture windows carry no microphone data.
- Home "score" became mean swing speed: the design's score had no defined formula.
- Battery shows "not measured" (no divider fitted) instead of the design's percent.
- CloudKit sync needs the iCloud entitlement on a paid team; without it storage is local only.
