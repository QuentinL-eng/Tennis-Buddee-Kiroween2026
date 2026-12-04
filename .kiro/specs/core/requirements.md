# Core library: requirements (Phase 0 scope)

Portable C11 library. Phase 0 delivers: config, units, orientation filter, impact detection, window packing, and the Python and Swift bindings. Shot analysis, physics sim and sweet-spot features get their own specs in later phases (the firmware spec needs a shot summary; see open question Q-FW1 in the firmware spec).

**C-1 Portability**
THE SYSTEM SHALL compile `core/` as C11 with no platform headers, no heap allocation (`malloc`, `calloc`, `realloc`, `free`) and no global mutable state; all state SHALL live in caller-provided structs.

**C-2 Single typed config**
THE SYSTEM SHALL define every tunable constant in `core/config.h`, each with a comment giving unit and provenance (measured, fitted or assumed), and SHALL generate Swift and Python views of it.

**C-3 Seeded facts**
THE SYSTEM SHALL record in `core/config.h`: sample rate 1000 Hz (measured); gyro range 2000 dps (measured, 0x05 to 0x07 repeat ±2000); window 384 ms pre + 64 ms post = 448 samples (measured); sweet spot 0.48 m from IMU (measured); racket length 0.686 m (measured); swing effective radius 1.15 m (**assumed; the swing-radius calibration fits it**); default sensor-to-racket matrix rows (0,-1,0),(-1,0,0),(0,0,-1) (fitted by robot, confirmed by gravity).

**C-4 Units**
THE SYSTEM SHALL provide `rk_units` converting raw counts to SI (m/s², rad/s) from range and sensitivity, and SHALL reject an unknown range code.

**C-5 Orientation filter**
WHEN fed accelerometer and gyro samples in SI units at 1 kHz, THE SYSTEM SHALL return a unit quaternion of the racket frame; WHEN fed a static gravity-only recording, THE SYSTEM SHALL converge to within a configured tolerance of the known orientation.

**C-6 Axis matrix**
THE SYSTEM SHALL apply a sensor-to-racket matrix (3x3, orthonormal, det +1) given at init; WHEN the matrix is not a rotation, init SHALL return an error.

**C-7 Impact detection (high-g)**
WHEN the high-g channel jumps by more than the configured threshold during a swing whose gyro magnitude exceeds the configured gate, THE SYSTEM SHALL emit one impact event with sample index and detector = highg_jump, and SHALL ignore further triggers within the configured refractory time.

**C-8 Impact detection (mic-confirmed)**
WHEN a mic trigger is signalled and a smaller high-g jump (configured threshold) occurs within the configured confirmation time, and the gyro magnitude exceeded the configured mic swing gate on some sample within the configured lookback before the jump, THE SYSTEM SHALL emit an impact event with detector = mic_confirmed. WHEN no confirming jump occurs, or the racket did not move (a tap on a still racket), THE SYSTEM SHALL emit nothing. (The gate was in the old firmware's impact.cpp and was missed in the first port; bench 2026-11-12 showed single taps reported as hits.)

**C-9 Saturation flags**
WHEN any sample of an impact window reaches the configured fraction of a channel's real clip point (sensitivity × 32767), THE SYSTEM SHALL set that channel's saturation flag on the window. (Flags live on the window, not the detector event, because the post-impact samples do not exist yet when the detector fires.)

**C-10 Window extraction**
WHEN an impact is emitted, THE SYSTEM SHALL provide a window of exactly 448 samples (384 before, 64 after) from the history ring, and SHALL flag the window if the history had a gap.

**C-11 Window packing**
THE SYSTEM SHALL pack a float SI window into int16 with explicit per-channel-group scales equal to the sensor sensitivities (`rk_scales_from_codes`, ADR 0004), so a window built from raw counts packs back to those exact counts, with quantisation error bounded by half a count otherwise.

**C-12 Bindings**
THE SYSTEM SHALL expose `core/` to Python (cffi) and Swift (SwiftPM C target) from the same C sources, with no re-implementation of any function in those languages.

**C-13 Golden tests**
WHEN a fixture with a manifest is replayed through `core/`, THE SYSTEM SHALL produce impact events equal to the committed golden file, from C, Python and Swift.

**C-14 Parity by construction**
THE SYSTEM SHALL have a demo script that replays one fixture from Python and Swift and prints identical events (byte-equal JSON).

**C-15 Determinism**
FOR the same input and config, THE SYSTEM SHALL return bit-identical output on host, ARM (Swift) and WASM, or the spec SHALL list the allowed float tolerance and why.

## Resolved questions
Q-C1 (tolerance): none needed. With `-ffp-contract=off` and no libm transcendentals (ADR 0006), outputs are bit-identical across languages and -O levels; goldens compare exactly.
Q-C2 (fixtures): four fixtures imported from the user's legacy data with proven gyro scales (core design, "Fixtures").
