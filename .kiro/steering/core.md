---
inclusion: fileMatch
fileMatchPattern: ["core/**", "replay/**", "fixtures/**", ".kiro/specs/core/**"]
---

# Core library (loaded only when working on `core/`, `replay/` or `fixtures/`)

Spec: `.kiro/specs/core/`. Requirement IDs are C-n.

## Rules
- C11, libc only, no heap in hot paths, no platform headers. The allowed headers are listed in
  `tools/deps_rules.yaml`; `make deps-check` enforces them.
- Deterministic floats: `-ffp-contract=off`, and no libm transcendentals (the `core_symbols` test fails the build).
  Use `rk_sincosf`/`rk_asinf` from `src/fmath.c`; `sqrtf` and `fabsf` are allowed. Why: ADR 0006.
- Every constant lives in `include/rk/config.h` as `/* unit | provenance | reason */`; `core/tools/gen_config.py --check`
  refuses unknown provenance tags and regenerates the Python and Swift views (`make core-config`).
- One `.c` per public header; state structs are public so callers allocate them, their fields are private.
- Ported algorithms come from the reference repo by reading only. Record the source in the constant's comment.

## Proof
- `make core-test`: Unity tests with ASan/UBSan, plus symbol and warning canaries.
- `make golden`: every fixture replayed through `rk_pipeline` from C, Python and Swift must give identical logs;
  `make shots` checks stroke typing against labelled fixtures.
- Golden files change only on purpose: the golden guard hook blocks edits unless the prompt says "update goldens".

## Bindings
Python (`core/bindings/python`, cffi; the cdef is built from the real headers) and Swift (`core/bindings/swift`).
A change to a public header is a change to every binding: run `make py-test swift-test`.
