# App (Phase 2): tasks

DRAFT, waiting for approval. Order matters; tasks 6 to 10 can run in parallel after task 5.

- [ ] 0. Commit Phase 1 work on `kiro-workflow`, merge `origin/main` (Home screen). Needs Quentin's OK.
- [ ] 1. App project: `apple/App/project.yml`, app entry, `make app-build` for iPhone and Mac. Test: build passes.
- [ ] 2. RacketKit package: `RacketLink`, `ShotAssembler`. Test: fixture shots assemble, duplicates dropped (APP-11).
- [ ] 3. `SimulatedRacketLink` emitting generated packets. Test: packets match protocol vectors (APP-3, APP-8).
- [ ] 4. Persistence + `SettingsStore`. Test: in-memory SwiftData round trip (APP-16).
- [ ] 5. Tab shell, routers, Home wired to real stores. Test: store tests + UI test of Home buttons (APP-1, APP-4, APP-5).
- [ ] 6. Racket tab: connect, status, forget, calibration flows (APP-6, APP-7).
- [ ] 7. Live + History + shot detail with swing film (APP-10, APP-12).
- [ ] 8. Match + Players + spoken score + tap gestures (APP-13, APP-14).
- [ ] 9. Insights (APP-15).
- [ ] 10. Recorder + OTA (APP-9, APP-17).
- [ ] 11. "Tap everything" UI test on every screen (APP-2).
- [ ] 12. Install on Quentin's iPhone; bench walk with the real racket (Quentin runs it).
