---
inclusion: always
---

# Tech

No version numbers here: exact pins live in the repo (`pyproject.toml`, `firmware/platformio.ini`,
`firmware/host/CMakeLists.txt`) and in ADR 0002, which `make versions-check` compares with what is installed.
Board facts load on demand with `#hardware-facts`; per-package rules load by file match (`core.md`, `firmware.md`,
`protocol.md`).

## Languages and tools
| Area | Choice |
|---|---|
| `core/` | C11, no heap in hot paths, no platform headers. Built with CMake (host, WASM) and as an ESP-IDF component. |
| `protocol/` | YAML schema `protocol/racket.proto.yaml`; generator in Python 3.12 (`protocol/gen/`), output committed to `protocol/generated/{c,swift,python,ts}` |
| Firmware | ESP-IDF on ESP32-C3, built with PlatformIO (`framework = espidf`). ADR 0007. |
| Host tests (C) | Unity via CMake/CTest, ASan + UBSan, `-Wall -Wextra -Werror` (core and `firmware/host`) |
| Python | 3.12, `uv` for env, `pytest`, `cffi` for bindings to `core/` |
| Swift | Swift 6, SwiftPM, C target wrapping `core/`, Swift Testing |
| Web | TypeScript, three.js, Emscripten for `core.wasm` |
| BLE bench client | Python `bleak` |
| Local model runtime | `AgentKit.LocalModelRuntime`: llama.cpp (GGUF) embedded, or any OpenAI-compatible server (Lemonade, `llama-server`). LFM2.5 facts (names, sizes, chat template, licence) go in an ADR before use. |

## Commands (targets; created by the foundations spec)
```
make protocol          # regenerate C/Swift/Python/TS bindings
make protocol-check    # regenerate, fail if git diff is non-empty
make core-test         # CMake build + CTest of core/ with sanitizers
make firmware-build    # pio run -e racket (ESP32-C3 image)
make firmware-test     # CMake host tests of firmware modules, sanitizers
make golden            # fixtures replayed through core from C, Python, Swift: logs must be identical
make wasm              # same replay compiled to WebAssembly, run under Node
make py-test           # pytest on bindings and ml/
make swift-test        # swift test in apple/RacketKit
make wasm              # build web/core.wasm
make ci                # all of the above
```

## Fixed measured facts
Live in `core/config.h` with unit and provenance (measured / fitted / assumed). Not repeated here so there is one copy.
