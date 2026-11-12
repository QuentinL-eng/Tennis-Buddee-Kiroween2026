# 0007. Firmware toolchain: ESP-IDF 6.1 via PlatformIO, host tests on CMake

Status: accepted (2026-11-11)

## Context
The build brief asks for ESP-IDF (or Arduino with an ADR), every dependency pinned, host tests with sanitizers,
and a firmware CI build that fails on warnings. `tech.md` had proposed ESP-IDF 5.3; current releases are newer.

## Decision
- ESP-IDF, not Arduino: native FreeRTOS tasks, NimBLE, OTA, NVS and partitions without an extra layer.
- PlatformIO Core 6.2.0 (`uv tool install platformio==6.2.0` with esptool's Python deps), platform
  `platformio/espressif32@7.1.3`, which brings ESP-IDF 6.1.0 (`framework-espidf 4.60100.0`) and
  `toolchain-riscv32-esp 15.2.0+20251204`. 7.1.3 rather than the three-week-old 8.0.0 major.
- core/ and the generated protocol are ESP-IDF components that compile the shared sources in place
  (`firmware/components/{core,tb_proto}`), with `-Werror` and `-ffp-contract=off` (ADR 0006).
- Host tests are a CMake project (`firmware/host`, `make firmware-test`) with ASan + UBSan, like core, instead of a
  PlatformIO native env: same flags and Unity pin as core, no ESP-IDF layout in host builds. FW-34 allows either.
- The app version is read from `firmware/main/fw_version.h` by `firmware/CMakeLists.txt`, not from `git describe`.

## Consequences
First build downloads ~1 GB into `~/.platformio`. Boot image today: 147.6 KB flash, 10.7 KB RAM. Upgrading ESP-IDF is
a new ADR plus a green `make ci` and a bench run.
