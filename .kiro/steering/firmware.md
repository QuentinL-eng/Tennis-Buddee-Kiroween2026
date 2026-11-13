---
inclusion: fileMatch
fileMatchPattern: ["firmware/**", ".kiro/specs/firmware/**"]
---

# Firmware (loaded only when working on `firmware/`)

Spec: `.kiro/specs/firmware/`. Requirement IDs are FW-n; every task names its IDs and its proof.

## Module rules
- `drivers_*` depend only on the ESP-IDF HAL. Only drivers touch registers, I2C, I2S or ADC. Raw counts become SI in
  one driver function; nothing later sees counts.
- `sampling` depends on drivers + ring buffer. `pipeline` depends on `core/` + ring buffer. Neither knows BLE.
- `link` is the only module that includes BLE headers. `backlog` reaches flash only through `storage.h`.
- Modules talk through typed events on queues from `components/events`. No cross-module globals, no `volatile`
  flags as messaging (`tools/deps_check.py` refuses both).
- A module's `include/<module>.h` is its whole interface. Logic that can run on the host is host-tested under
  `firmware/host` (Unity, ASan/UBSan); device-only glue stays thin.
- Maths belongs in `core/`. Firmware calls `rk_*`; it never re-implements a filter, detector or analysis.
- Features that cannot work are absent, not half-built.

## Tasks and timing
Each FreeRTOS task documents priority, core, stack and worst-case time; the measured table is checked against the
racket by `tools/check_task_doc.py`:
#[[file:firmware/docs/tasks.md]]

Flash erases stall every task that runs from flash. Anything that erases must be paced so sampling keeps up
(see the backlog comments in `main/link_task.c`).

## Build and test
`make firmware-build` (PlatformIO, ESP-IDF; toolchain decision in ADR 0007), `make firmware-test` (host tests).
The toolchain pins:
#[[file:firmware/platformio.ini]]

## Bench
Bench scripts are in `firmware/bench/` and run from the user's Terminal (Bluetooth needs it). The USB console
(`help`, `status`, `reset-reason`, `gyro sweep`) works from anywhere the serial port does. `/hardware-facts` loads the
board facts; `/bench-run` walks the demo.
