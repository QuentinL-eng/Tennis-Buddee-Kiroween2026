---
inclusion: always
---

# Engineering principles (apply to every spec and task)

1. **One implementation per algorithm.** Shot analysis, physics sim, sweet-spot feature extraction and orientation filter exist once, in `core/`, and are wrapped for Swift, Python, WASM and firmware. No mirror, port or copy in another language.
2. **One source of truth for the wire protocol:** `protocol/racket.proto.yaml`. C, Swift, Python, TS code is generated. A hand-written packet struct outside `protocol/generated/` is a bug.
3. **SI units past the driver.** Raw counts are converted in one place (the IMU driver). Every packet states its scale explicitly. No data in units of a sensor not on the board. A flag never changes how a field decodes unless generated code checks that flag.
4. **No god objects.** Small single-purpose stores, services, dependency injection. No file over ~300 lines without a reason at its top.
5. **Persistence has one home:** SwiftData (CloudKit) for sessions and shots; one typed settings store for preferences. No scattered `UserDefaults`, no JSON saved from `didSet`.
6. **Every recording is self-describing:** manifest with firmware version, protocol version, sensor scales, sensor-to-racket matrix, sample rate, gaps, device and app version.
7. **Magic numbers live in `core/config.h`** with unit and provenance (measured, fitted or assumed) in a comment.
8. **No legacy modes.** Protocol v2: one production mode, one debug mode.
9. **The language model never produces a number.** Enforced in code (placeholders, digit rejection), not in prompts.
10. **Validation data stays clean.** Splits fixed by session and player before tuning, hashed, test split evaluated once per release.
11. **Tests ship in the same task as the code.** Core algorithms have golden-file tests from `fixtures/` recordings, each with a manifest.
12. **No dead code, no historical docs.** Decisions go in `docs/adr/`. Experiment output goes in gitignored `runs/`.

## Task workflow
- Before a task, state: the requirement IDs it satisfies and the test that proves it.
- A task is done when that test passes, not when code compiles.
- Compiler warnings fail the build.
- If the prompt or a spec is ambiguous or looks wrong, ask. Do not build on a guess.
- Do not remove or weaken a test to make a task pass.

## Firmware-specific
No `volatile` flags as messaging. Each task documents priority, core, stack, worst-case time. A module's header is its whole interface. Features that cannot work (e.g. OTA) are not shipped half-built; they are absent until complete.

## Honest data
Never invent data (e.g. battery voltage with no divider fitted: report "not fitted"). Assumed values are labelled assumed until a calibration fits them.
