---
inclusion: always
---

# Structure and dependency rules

```
protocol/        schema + generator + generated/{c,swift,python,ts}
core/            portable C11 library: config, units, orientation, impact, shot, physics, sweet-spot features
firmware/        ESP32-C3 project; modules under firmware/components/<module>/ (include/<module>.h is the whole public interface)
apple/RacketKit  BLE client, generated decoding, Swift wrapper over core/, recording, replay
apple/AgentKit   LocalModelRuntime, tool registry, grounded renderer
apple/App        SwiftUI app; feature folders Live, History, Insights, Racket, Match, Coach, Social
apple/Watch      watchOS app
apple/Glasses    Ray-Ban Display adapter (build flag, optional)
web/             emulator (three.js + core.wasm) + local agent proxy
agent/           tool schemas (single source), dataset generator, eval harness, fine-tune
ml/              audio + shot models, training (Python, uses core/ bindings)
rig/             optional ground-truth rig; nothing depends on it
backend/         Supabase schema + tests
fixtures/        small real recordings, each with a manifest, plus golden replay outputs
replay/          golden replay of fixtures through rk_pipeline from C, Python and Swift
docs/adr/        NNNN-title.md decision records
tools/           repo checks (skeleton, fixtures, dependency rules); not shipped
runs/            gitignored experiment output
```

## What may import what (arrows go down only)

This table is machine-read by `tools/deps_check.py` (`make deps-check`): column 1 and 2 hold only
backticked package paths, or `none`. Module names and restricted headers live in `tools/deps_rules.yaml`.

| Package | May depend on | Notes |
|---|---|---|
| `core` | none | libc only (header list in `tools/deps_rules.yaml`) |
| `protocol` | none | the generator; reads the schema |
| `protocol/generated` | none | generated, never hand-edited |
| `protocol/tests` | `protocol`, `protocol/generated` | cross-language conformance tests and golden vectors |
| `firmware` | `core`, `protocol/generated` | C bindings |
| `apple/RacketKit` | `core`, `protocol/generated` | Swift bindings |
| `apple/AgentKit` | `agent`, `apple/RacketKit` | generated tool schemas; RacketKit types for tool results |
| `apple/App`, `apple/Watch` | `apple/RacketKit`, `apple/AgentKit` | |
| `apple/Glasses` | `apple/RacketKit` | reached from App through one adapter protocol |
| `web` | `core`, `protocol/generated`, `agent` | core as WASM, TS bindings, generated tool schemas |
| `ml`, `agent` | `core`, `protocol/generated` | Python bindings |
| `rig` | `core`, `protocol/generated`, `ml`, `agent` | nothing may depend on `rig` |
| `backend` | none | |
| `replay` | `core`, `protocol/generated` | fixture replay runners; nothing depends on it |
| `tools` | none | reads files, imports no package |

**Nothing depends on `apple/App` or `rig`.** A package may always import itself.

## Firmware-internal rules
- `drivers/*` depend only on ESP-IDF HAL. Only drivers touch registers, I2C, I2S or ADC.
- `sampling` depends on drivers + ring buffer. `pipeline` depends on `core/` + ring buffer. Neither knows BLE.
- `link` is the only module that includes BLE headers. `backlog` talks to flash only through a storage interface.
- Modules talk through typed events on queues defined in `firmware/components/events`. No cross-module globals.

## App-internal rules
Views -> stores -> services -> hardware/disk. No view imports BLE or SwiftData. No store imports a view.

## File rules
No file over ~300 lines unless a comment at the top gives the reason. Generated files are exempt and marked `GENERATED, DO NOT EDIT`.
