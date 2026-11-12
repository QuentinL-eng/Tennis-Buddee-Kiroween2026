---
inclusion: always
---

# Tech

Versions marked (propose) are my proposals. Each gets pinned exactly in the repo and confirmed by an ADR at the first task that uses it.

## Languages and tools
| Area | Choice |
|---|---|
| `core/` | C11, no heap in hot paths, no platform headers. Built with CMake (host, WASM) and as an ESP-IDF component. |
| `protocol/` | YAML schema `protocol/racket.proto.yaml`; generator in Python 3.12 (`protocol/gen/`), output committed to `protocol/generated/{c,swift,python,ts}` |
| Firmware | ESP-IDF 6.1.0 on ESP32-C3, built with PlatformIO 6.2.0 (`platformio/espressif32@7.1.3`, `framework = espidf`). ADR 0007. |
| Host tests (C) | Unity 2.6.1 via CMake/CTest, ASan + UBSan, `-Wall -Wextra -Werror` (core and `firmware/host`) |
| Python | 3.12, `uv` for env, `pytest`, `cffi` for bindings to `core/` |
| Swift | Swift 6, SwiftPM, C target wrapping `core/`, Swift Testing |
| Web | TypeScript, three.js, Emscripten for `core.wasm` |
| BLE bench client | Python `bleak` |
| Local model runtime | `AgentKit.LocalModelRuntime`: llama.cpp (GGUF) embedded, or any OpenAI-compatible server (Lemonade, `llama-server`). LFM2.5 facts (names, sizes, chat template, licence) go in an ADR before use. |

## Hardware pins
I2C SDA=D4, SCL=D5, IMU addr 0x6A, SDO to GND, CS to 3V3. Mic SCK=D1 (GPIO3), WS=D2 (GPIO4), SD=D3 (GPIO5), left slot, 16 kHz, 32-bit: read from the old firmware's I2S setup (the build prompt's D6/D7/D10 is wrong for this PCB). Optional battery sense A0 via 220k/220k divider.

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
