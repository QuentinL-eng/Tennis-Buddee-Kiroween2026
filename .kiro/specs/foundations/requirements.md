# Foundations: requirements

Phase 0 skeleton: repo layout, build entry points, CI, fixtures format, ADR folder.

## Requirements

**F-1 Repository skeleton**
WHEN the repository is cloned, THE SYSTEM SHALL contain the folders listed in `structure.md`, each with a README of at most 10 lines stating its purpose and allowed dependencies.

**F-2 Single build entry**
WHEN a developer runs `make ci`, THE SYSTEM SHALL run protocol generation check, core tests, firmware build, firmware host tests, Python tests, Swift tests and the WASM build, and exit non-zero if any step fails.

**F-3 Warnings fail**
WHEN any C, C++ or Swift compile step emits a warning, THE SYSTEM SHALL fail that step.

**F-4 Sanitizers**
WHEN host C tests run, THE SYSTEM SHALL build them with AddressSanitizer and UndefinedBehaviorSanitizer and fail on any report.

**F-5 Fixture manifest**
WHEN a recording exists under `fixtures/`, THE SYSTEM SHALL have a sibling `<name>.manifest.json` containing: firmware version, protocol version, sensor scales (accel g, gyro dps, high-g g), sensor-to-racket matrix, sample rate, gaps detected, device and app version, SHA-256 of the data file.

**F-6 Fixture validation**
WHEN `make fixtures-check` runs, THE SYSTEM SHALL fail if any fixture lacks a manifest, any manifest field is missing, or any hash does not match.

**F-7 ADR folder**
WHEN a decision changes tools, versions or architecture, THE SYSTEM SHALL record it as `docs/adr/NNNN-title.md` (context, decision, consequences, at most one page).

**F-8 No generated-file drift**
WHEN CI runs, THE SYSTEM SHALL fail if regenerated bindings differ from committed ones (see `protocol` spec P-5).

**F-9 Ignored output**
THE SYSTEM SHALL gitignore `runs/`, build directories and model weights.

**F-10 Dependency rule check**
WHEN `make deps-check` runs, THE SYSTEM SHALL fail if any source file imports a package not permitted by `structure.md`.

## Open question
Q-F1: Golden tests need real recordings; each fixture manifest records where its data came from. See the review notes.
