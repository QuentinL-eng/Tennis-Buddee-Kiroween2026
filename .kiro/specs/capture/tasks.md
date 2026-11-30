# Capture: tasks

DRAFT. Order follows Quentin's deliverables. Before each task: state the requirement IDs and the test. A task is
done when its test passes. Commands: `make core-test`, `make py-test`, `make swift-test`, `make app-build`,
`make app-test`, `make ci`. New targets to add: `make capture-test` (labelling and fit tests in `ml/`).

Device-only checks (camera, drive, heat) cannot run in the simulator or in my shell. Quentin runs them; the task
says what to run and what result to send back.

- [ ] 1. **Spike: 240 fps to a USB-C SD reader.** Requirements: CAP-2, CAP-7, CAP-8, CAP-9. Minimal throwaway
      app target `apple/Spikes/CaptureDrive` (deleted after the ADR, principle 12). Cases, each run on the iPhone 16
      for 5 minutes at 1080p 240 fps with the shutter fixed: (a) writer to the drive with `AVAssetWriter`;
      (b) `AVCaptureMovieFileOutput` to the drive; (c) drive pulled out mid-recording; (d) screen lock and
      auto-lock; (e) app sent to background; (f) phone asleep while the drive stays plugged; (g) the same to internal
      storage as control. Measure: dropped frames, mean frame period, write speed, file playable, data before the
      fault readable, phone temperature state at the end.
      Test: the spike prints a table; pass = zero dropped frames in (a) or (b), and playable files after (c) to (f).
      Output: `docs/adr/0011-capture-storage.md` with the table and the decision (external drive, or internal with
      offload, CAP-9). **Stop here for the result if it fails.**
- [x] 2. **Manifest and file formats.** CAP-13, CAP-5, CAP-25. Done 2026-11-20: `ml/tb_ml/capture/schema/` (session manifest,
      labels), `ml/tb_ml/capture/formats.py` (stamped file, validators), `replay/FORMAT.md` stamped variant,
      `ml/tests/test_capture_formats.py` (37 tests). Spec text: Test: the example manifest is accepted and each missing field or broken capture rule is refused; Property 5 (stamped copy of `indoor_fh_8` replays identically).
- [x] 2a. **Racket results first (CAP-41).** Checked on the current firmware: `shots_make_summary` puts core's analysis
      into every `ShotSummary` (`not_available` only when core could not analyse or a value does not fit; never
      invented); `link_sm` sends summary and chunks, resends until acked; backlog keeps them in RAM and flash
      (`exactly_once.py` PASS on the racket, 7 shots over two boots). Host tests: 20 of 20 pass (`test_shots`,
      `test_link_sm`, `test_backlog`, `test_pipeline` and others). Still to do inside 2b, before any raw code is
      merged: a new host test `test_link_ext` proving that with an extension running and a full transmit
      queue, every summary and every window chunk is still delivered once, in order, and the same bytes as without
      the extension. The app side of CAP-41 is in task 6 and 7.
- [~] 2b. (host part done 2026-11-17: extension store and scheduler, link_ext, reserve guard, sampling hook, SetMode raw_debug,
      `extension_span.py` + its analysis tests; firmware image builds. Flashed 2026-11-17; store depth measured: 1024 (2048 breaks BLE). Still open: the bench run `extension_span.py` from Quentin's Terminal.) **Middle-out extension in the firmware and bench measurement.** CAP-37, CAP-38, CAP-39, CAP-40 (and
      firmware spec FW-17). Schema: doc change only (a block stays 8 samples; 12 would not fit an iPhone). New `extension` component: sample store,
      cursor pair, scheduler in `link`, config constants. First step: measure free heap with BLE up and set the store
      depth from it. Test (host): blocks go alternately before and after, nearest first; `fwd` never passes `now`;
      a new shot replaces the cursors and counts abandoned samples; a full TX queue drops extension blocks only
      (a shot is never delayed or lost: `test_link_ext`, a property test over random queue states, runs first); production mode sends none;
      raw_debug leaves on reboot. Bench (Quentin plugs in): `firmware/bench/extension_span.py` over 10 minutes of
      hits prints per shot span before and after, abandoned total, shot loss. Output: numbers in
      `docs/adr/0014-raw-stream.md`. Racket USB is exclusive, so I do this alone.
- [x] 3. **Receive stamps in RacketKit.** CAP-16, CAP-6 (Q-CAP3 allowed). Done 2026-11-20: `StampedPacket`, `HostClock` (system
      clock = mach absolute time ns, the clock video and audio use), `RacketLink.onStampedPacket`. `BLERacketLink` reads the
      clock first thing in `didUpdateValueFor`, before hopping to the main actor; `SimulatedRacketLink` stamps in `emit`;
      both take an injected clock. `onPacket` is unchanged, so the app is untouched (`make app-build` ok). Tests
      (`StampTests`, 3): one clock read per packet at delivery, order kept, bytes equal the decoded packet; junk bytes
      are not a packet; stamps of a racket 50 ppm off with a random, never-negative delay go through core's clock fit
      and give back the drift (< 1 ppm) and the line to within 0.2 ms.
- [x] 4. **Clock fit in `core/`.** CAP-17, CAP-21. Done 2026-11-20: `core/include/rk/clock.h`, `core/src/clock.c`
      (`rk_clock_fit`, `rk_clock_host_ns`), constants in `config.h` (all assumed except the 240 fps definition), Python
      (`tb_core.clock_fit`) and Swift (`Core.clockFit`) bindings. Tests: `core/tests/test_clock.c` (7: known line,
      drift -100..100 ppm, slow-packet burst, too short, clock jump refused, bad arguments and reboot, small scratch,
      plus the golden bits), `core/bindings/python/tests/test_clock.py`, Swift `clockFitHasTheSameBitsAsCAndPython`,
      property test `ml/tests/test_clock_property.py`. C, Python and Swift give the same bits. The fit leaves the
      shortest delivery delay inside the offset; task 5 removes it per shot.
- [ ] 5. **Per-shot refinement in `core/`.** CAP-18, CAP-19, CAP-20, CAP-21. `rk_clock_refine_shot`, audio onset,
      sound-travel correction. Test: synthetic click at a known time, plus noise; residual reported; Property 2;
      distance and temperature change the result by the known amount; no onset gives status failed.
- [ ] 6. **Capture services.** CAP-2 to CAP-4, CAP-7, CAP-8, CAP-10, CAP-14, CAP-15. `CameraService` (+ fake),
      `SegmentWriter`, `StorageTarget`, `PacketWriter`, `HealthMonitor`, `CaptureSession`. Test: `CaptureTests` in
      the simulator with fakes: segments rotate, removal and interruption close files cleanly, crash repair,
      health thresholds (CAP-11) for each input; no view imports BLE or disk (`make deps-check`).
- [ ] 7. **Per-shot log.** CAP-12. `ShotLogStore`, defaults, manual add, edit after the set. Test: `ShotLogTests`
      (shot takes defaults; edit keeps shot id; manual shot has a video time; duplicate shot ids dropped).
- [ ] 8. **Capture screens.** CAP-1, CAP-3, CAP-10, CAP-11, CAP-12. Capture entry in the Racket tab, set-up screen,
      recording screen with live health, shot log sheet. Test: UI test with simulated racket and fake camera taps
      every control (APP-2 rule); locks and warnings show for injected inputs.
- [ ] 9. **Device run (Quentin).** CAP-2, CAP-3, CAP-8, CAP-32. Install on the iPhone 16, record 5 minutes with the
      real racket on the chosen storage. Test: manifest complete; frame CSV shows 240 fps within tolerance; packet
      file replays; clock fit runs on it (task 10).
- [ ] 10. **Clock run script.** CAP-17, CAP-18, CAP-20, CAP-13. `ml/capture/align.py`: reads a session, extracts
      audio snippets per shot, calls the core bindings, writes the clock block into the manifest and per-shot
      status. Test: on the synthetic session from `synth.py` residuals match the planted offsets; on task 9 data it
      prints the residual table.
- [ ] 10a. **Merge IMU timeline.** CAP-39, CAP-40. `ml/capture/merge_imu.py`. Test: blocks in any order and overlapping
      windows give one timeline; exact gaps; span per shot matches a planted case.
- [ ] 10b. **Verify a copied session.** CAP-35, CAP-36. `ml/capture/verify.py`. Test: a copy with one file changed,
      one missing, and one clean; each is named correctly; shot-completeness counts in the manifest are checked.
- [ ] 11. **Synthetic session generator.** For testing tools. `ml/capture/synth.py`: ball with pattern, known
      speed, spin, camera, plane; racket packets with planted offset and drift. Test: it reproduces itself from a
      seed, and the planted truth is read back by task 10.
- [ ] 12. **Ball track and speed.** CAP-22, CAP-25, CAP-26. Test: synthetic sessions across speeds 5 to 45 m/s:
      error inside the stated confidence; failure reasons hit for no ball, no scale, ball lost, bad clock.
- [ ] 13. **Spin.** CAP-23. `ball_pattern.yaml`, rotation fit. Test: synthetic spin from 50 to 700 rad/s recovered;
      above `pi * fps` returns `ambiguous`; pixel size below the limit returns a reason.
- [ ] 14. **String prints.** CAP-24. Test: synthetic print images at known positions; photo with no string bed
      corners fails with a reason.
- [ ] 15. **Splits.** CAP-27, CAP-30, CAP-34. `ml/capture/split.py`. Test: Property 4; hash mismatch refuses fit;
      test set holds a session and a player unseen in train.
- [ ] 16. **Collision parameters in `core/`.** CAP-28, CAP-31. `rk_collision_params_t`, `rk_shot_profile_t` carries it;
      defaults equal today's constants, so goldens do not change. Test: `make core-test`, `make golden`
      unchanged, bindings updated (`make py-test swift-test`).
- [ ] 17. **Fit and report.** CAP-28, CAP-29, CAP-34. `ml/capture/fit.py`, `report.py`. Test: on synthetic labels
      with planted parameters the fit recovers them within the reported uncertainty; the report shows old and new
      constants side by side and the label noise line; refuses without a valid split.
- [ ] 18. **Pilot (Quentin and me).** CAP-32. 30 to 50 shots, one player, one session. Test: clock residual under one
      frame on at least 90% of shots; no recording lost. Output: `runs/` report and a short ADR `0012`.
- [ ] 19. **Data collection.** CAP-33. 3 sessions, 2 to 3 players per Q-CAP2. Test: the counts in CAP-33 from
      `labels.json` (script `ml/capture/coverage.py`).
- [ ] 20. **Accept fit into `core/`.** CAP-31, CAP-29, CAP-30. One test-set run for the release tag; fitted constants
      written to `config.h` with provenance `fitted`; `rk_shot_uncertainty` in `core/` with bindings (no protocol change). Test: `make ci` green; goldens updated only on purpose; the report states
      held-out agreement with video labels.

## Dependencies between tasks
1 first. 2 before 3, 6, 10. 2b before 9 and before `merge_imu.py` in 10 (and the firmware flash needs the racket plugged in). 3 before 6. 4 before 5 before 10. 11 before 12 to 14. 15 before 17. 16 before 17.
9 needs 1 to 8. 18 needs 9 to 17. 19 needs 18. 20 needs 19.
Tasks 4 to 5, 11 to 14 and the app tasks 6 to 8 do not depend on each other and could run in parallel.
Bench or device tasks (1, 9, 18, 19) use the phones and racket, so they are done one at a time.
