# Core library: design

## Layout
```
core/
  include/rk/        # public headers, one per module
    config.h  units.h  orient.h  impact.h  window.h  pack.h  version.h
  src/               # one .c per header
  tests/             # Unity + golden-file tests
  bindings/python/   # cffi build script (reads include/rk/*.h)
  bindings/swift/    # module map for SwiftPM C target
  CMakeLists.txt
```
SwiftPM C target points at `core/` sources via a symlink-free path layout (`apple/RacketKit/Sources/CCore` uses `publicHeadersPath`); Package.swift references `../../core`. If SwiftPM cannot reach outside the package root, add a generated copy step to `make` (flagged for review; not a second implementation, only a file copy).

## Data shapes
```c
typedef struct { float ax, ay, az; float gx, gy, gz; float hx, hy, hz; } rk_sample_t; // SI: m/s², rad/s, m/s²

typedef struct { float w, x, y, z; } rk_quat_t;

typedef struct {
  uint32_t sample_index;
  uint8_t  detector;     // rk_detector_t
  uint8_t  saturation;   // bitfield
  uint8_t  gap_in_window;
} rk_impact_t;

typedef struct rk_orient rk_orient_t;       // state struct, size exposed via rk_orient_size(), caller supplies storage
typedef struct rk_impact_det rk_impact_det_t;
```
All state structs are defined in headers so callers can place them statically. No opaque heap objects.

## Orientation filter
Madgwick-type gradient-descent filter (propose, ADR 0003 compares against Mahony on a gravity fixture). Gain from `config.h`. Takes dt from sample timestamps, not an assumed constant.

## Impact detector (state machine)
```
IDLE --(gyro_mag > GATE)--> ARMED
ARMED --(|Δhighg| > JUMP)--> EMIT --> REFRACTORY --(time)--> IDLE
IDLE/ARMED --(mic_trigger)--> MIC_PENDING --(Δhighg > SMALL_JUMP within CONFIRM_MS)--> EMIT
MIC_PENDING --(timeout)--> IDLE
```
Thresholds live in config. The old inline values (10 g jump, 290 dps gate) are carried only as `assumed` starting values until fitted on fixtures.

## Window
History ring of 448+margin samples, caller-provided storage. `rk_window_extract` copies 448 samples ending 64 samples after impact; the pipeline calls it once 64 post-samples arrived.

## Packing
Per-channel-group scale = sensor sensitivity in SI (`rk_scales_t`), never range / 32767: at ±2000 dps the sensor reaches ~2294 dps before it clips (ADR 0004). Scales go into every protocol WindowChunk.

## Config generation
`core/config.h` is the source. `tools/gen_config_views.py` parses X-macro entries and writes Swift and Python constants. Config entry format:
```c
RK_CFG(GYRO_RANGE_DPS, 2000, "dps", MEASURED, "FS_G codes 0x05-0x07 repeat ±2000 on LSM6DSV320X")
```

## Sequence: replay
```
fixture.bin --decode(generated)--> rk_sample_t[] --> rk_orient_update
                                                  --> rk_impact_feed --> rk_impact_t --> rk_window_extract
golden.json <== compare ==> events
```

## Fixtures (plan, from `~/Projects/Hardware/Smart Racket Data`, read-only)

Legacy `.tbrec` = headerless 44-byte records: f64 time (s) + 9 × f32 (ax..az g, gx..gz rad/s, hx..hz g). They state no
firmware or scale, so a recording becomes a fixture only when its gyro scale is proven by a sidecar or by the robot.

| Fixture | Source | Gyro scale proof | Correction | Tests |
|---|---|---|---|---|
| `robot_static_tip_up`, `robot_static_face_up` | `room-2026-10-29/runs_gyrofix/run074,075` + arm CSV | robot kinematics: IMU/arm rate = 2.001 (`results/alignment.csv`) | gyro × 0.5 (already in `runs_gyrofix`) | orientation vs gravity; default matrix |
| `robot_forehand_fast_01`, `robot_backhand_fast_01`, `robot_abrupt_stop_01` | same, trimmed to motion ± 2 s | same | same | orientation vs arm pose; impact detector (no false hits in air swings) |
| `indoor_fh_8` | `indoor-2026-10-30-194536` (8 windows, user labels: all forehands) | `link.json`: fw 1.6, gyro4000dps flag on a ±2000 chip | gyro × 0.5 | impact replay finds each hit at window index 384 |
| `court_20261104_210141` | `real_sessions/raw` (45 windows) | `link.json`: fw 1.9, flag off | none | impact replay; later shot-summary goldens |

File format: a stream of protocol v2 messages, each prefixed with a u16 length (`RawBlock` for continuous slices,
`WindowChunk` for windows), so fixtures, firmware replay and the apps share the generated decoder. Values are
re-quantised to the v2 sensitivities (≤ 0.5 count error) and the manifest records the source file, its SHA-256 and every
correction applied (`derived_from`). Importer: `ml/tools/import_legacy.py` (data tooling lives in `ml/`).
Golden outputs: `fixtures/<name>.golden.json`, compared exactly first (Q-C1); a tolerance is added only if a platform
actually differs, with the reason recorded.

## Test strategy
- Unit: units, matrix check, state machine transitions (table driven).
- Property: pack/unpack error ≤ 1 count.
- Golden: fixtures -> events JSON, compared in C, Python and Swift.
- Sanitizers on; a grep test fails the build if `malloc|calloc|realloc|free` appears in `core/src`.
