# Foundations: design

## Top-level Makefile
Thin wrapper. Each target calls one tool (CMake, pio, pytest, swift, emcc). No logic in the Makefile.

## Layout of build files
```
Makefile
core/CMakeLists.txt        # library + tests, options: SANITIZE, WASM
firmware/platformio.ini    # envs: racket, native (host tests)
protocol/Makefile          # gen, check
ml/pyproject.toml          # uv project; cffi build of core
apple/RacketKit/Package.swift
```
One PlatformIO env per purpose. Probe programs do not exist; the diag console replaces them.

## Fixture manifest (JSON)
```json
{
  "manifest_version": 1,
  "name": "forehand_flat_001",
  "data_file": "forehand_flat_001.bin",
  "data_sha256": "…",
  "firmware_version": "2.0.0",
  "protocol_version": 2,
  "sample_rate_hz": 1000,
  "scales": {
    "accel_range_g": 16, "gyro_range_dps": 2000, "highg_range_g": 320
  },
  "sensor_to_racket": [[0,-1,0],[-1,0,0],[0,0,-1]],
  "gaps": [],
  "device": "XIAO-C3 #1",
  "app_version": "…",
  "notes": "…"
}
```
Data files are the protocol v2 window format (generated decoder reads them), so one decoder serves fixtures, firmware replay and apps.

## Dependency check
`tools/deps_check.py` parses the allowed-edge table directly from `structure.md` (single copy). `tools/deps_rules.yaml` holds only what `structure.md` does not say: each package's module names per language, the libc header list for `core`, and restricted headers (BLE only in `link`, I2C/I2S/ADC only in drivers, flash only in `storage`/`ota`). It scans `#include`, Swift `import`, Python imports (AST) and TS/JS `import`/`require`. Package manifests (Package.swift, package.json) are checked by the same rules when those files land.

## CI
GitHub Actions, macOS runner for Swift, Linux for the rest. Jobs map 1:1 to make targets.

## Correctness properties
Most foundation requirements are one-off facts about the repo (F-1 to F-4, F-7 to F-9), checked by example.

### Property 1: any broken manifest fails the fixture check
*For any* fixture whose manifest lacks a required field or whose data hash differs, `make fixtures-check` fails and
names the fixture.
**Validates: Requirements F-5, F-6**
Test: not yet a property test (example-based in `tools/tests/test_fixtures_check.py`).

### Property 2: any forbidden import fails the dependency check
*For any* source file in package A that imports package B, `make deps-check` fails exactly when the structure.md
table does not allow A -> B.
**Validates: Requirements F-10**
Test: not yet a property test (example-based in `tools/tests/test_deps_check.py`).
