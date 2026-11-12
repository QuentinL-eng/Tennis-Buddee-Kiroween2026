# 0003. Shots are computed on the racket

Status: accepted (2026-11-11)

## Context
The IMU samples at 1 kHz. In the old system, streaming raw samples over BLE on court delivered only about 17%
of them (measured), so the phone could not see most impacts in full.

## Decision
Impact detection and the shot summary run on the racket, through `core/`. The racket sends one acked summary
per shot, then the 448-sample window in chunks, with a RAM + flash backlog when the link is slow or absent.
Raw streaming survives only as the debug mode.

## Consequences
The same `core/` code must run on the ESP32-C3 (no heap in hot paths, float32 maths). Shot quality no longer
depends on BLE throughput; the window still reaches the app for review and training, just later.
