# 0006. Core float results are bit-identical on every build

Status: accepted (2026-11-11). Resolves core open question Q-C1 (no tolerance needed).

## Context
The first golden replay gave identical logs from C (-O0) and Swift (debug) but different last bits from Python
(core built at -O2). Measured cause: at -O2 clang merges `sinf` + `cosf` into Apple's `__sincosf_stret`, which
rounds differently; `-fno-builtin-sincosf` does not stop it. FMA contraction (`a*b + c` in one rounding) is a
second, optimisation-dependent source. libm also differs between macOS, the ESP32-C3 toolchain and Emscripten.

## Decision
1. Core is always compiled with `-ffp-contract=off` (CMake, cffi, SwiftPM, replay, firmware).
2. Core calls no libm transcendental function. It uses `core/src/fmath.c` (sin/cos from + and * only, error < 2e-7
   on [-pi, pi]). `sqrtf` and `fabsf` stay: IEEE-754 requires them to be exact.
3. The `core_symbols` CTest fails on any undefined reference to a libm transcendental (`core/tools/check_symbols.py`).

## Consequences
Golden replay logs compare exactly: Python (-O2), C (-O0 + sanitizers), Swift (debug) and WebAssembly
(Emscripten 7.0.0, -O2, run under Node) produce identical output for every fixture (`make golden`, `make wasm`).
Every new core algorithm that needs trig, exp or log must add it to `fmath.c` with an accuracy test. The racket
(ESP32-C3, soft-float) should match too; that is verified by firmware task 12, not assumed.
