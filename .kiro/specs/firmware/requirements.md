# Firmware (Phase 1): requirements

Full rewrite on ESP32-C3. Old firmware is reference for behaviour and register values only.

## Drivers
**FW-1 IMU range readback**
WHEN the IMU is configured, THE SYSTEM SHALL write the range registers, read them back, and refuse to start streaming if any readback differs from the request.

**FW-2 Range change only when stopped**
WHEN a range change is requested while sampling runs, THE SYSTEM SHALL stop sampling, apply and verify the range, then restart, and SHALL report the change in status.

**FW-3 Gyro range**
THE SYSTEM SHALL pin the gyro at ±2000 dps and SHALL NOT use FS_G codes 0x05 to 0x07 as a ±4000 setting.

**FW-4 SI at the driver**
THE SYSTEM SHALL convert raw counts to SI in exactly one function in `drivers/lsm6dsv320x`; no later module SHALL see raw counts.

**FW-5 IMU lost-settings**
WHEN the IMU registers no longer match the expected configuration, THE SYSTEM SHALL re-initialise, increment a re-init counter and report it in status.

**FW-6 Mic driver**
THE SYSTEM SHALL capture I2S audio by DMA, count clipped samples, and check byte order at boot, reporting failure in status.

**FW-7 Battery honesty**
WHEN no divider is fitted, THE SYSTEM SHALL report `NotFitted`, never a voltage. WHEN fitted, it SHALL report volts from the ADC with the divider ratio in config.

## Sampling and pipeline
**FW-8 1 kHz FIFO drain**
THE SYSTEM SHALL drain the IMU FIFO at 1 kHz into a lock-free ring with per-sample timestamps and a gap counter, in a task that does nothing else.

**FW-9 No missed reads**
THE SYSTEM SHALL record the worst-case FIFO read latency and SHALL report overruns in status; hardware-in-the-loop test SHALL assert zero overruns over 10 minutes of swinging.
IF the FIFO overruns, THEN THE SYSTEM SHALL count the lost samples as a gap and SHALL keep every later sample index equal to its true sample slot: the samples left in the FIFO are placed by the FIFO level and the clock, not by the size of one read.
IF the IMU is re-initialised while streaming (FW-5 recovery, a bench routine), THEN THE SYSTEM SHALL count the samples missed meanwhile as a gap, and later sample indices SHALL again equal their true sample slots.

**FW-10 Pipeline on core**
THE SYSTEM SHALL compute orientation, impacts and shot summaries only by calling `core/`; firmware SHALL contain no signal-processing maths of its own.

**FW-11 Hit events**
WHEN `core/` reports an impact, THE SYSTEM SHALL emit a typed event with detector, saturation flags and the 448-sample window.

**FW-12 Tap gestures**
WHEN single, double or triple taps occur on the handle and no swing or ball impact is in progress, THE SYSTEM SHALL emit a tap event; swings and ball impacts SHALL NOT produce tap events. (Tap algorithm lives in `core/`; see Q-FW3.)

**FW-13 Pose stream**
WHILE a client is subscribed to `pose`, THE SYSTEM SHALL send orientation at about 30 Hz.

## Link and protocol
**FW-14 Generated GATT only**
THE SYSTEM SHALL build all GATT definitions and packets from `protocol/generated/c`; `link` SHALL be the only module including BLE headers.

**FW-15 Acked delivery**
WHEN a shot occurs, THE SYSTEM SHALL send the summary, then window chunks; WHEN the app acks, THE SYSTEM SHALL free the slot; WHEN chunks are re-requested, SHALL resend them; WHEN no ack arrives within the configured timeout, SHALL resend.

**FW-16 Exactly once**
FOR a link drop mid-window or a racket reboot, THE SYSTEM SHALL deliver every unacked window to a reconnecting client, and the client SHALL see each shot id exactly once after dedup.
IF a stored record cannot be delivered (its payload is not a whole shot, or its shot id differs from the id in its ShotSummary), THEN THE SYSTEM SHALL drop it, count it, and deliver the records behind it.

**FW-17 Modes**
THE SYSTEM SHALL support production and raw_debug modes only; raw_debug SHALL be left on reboot.

**FW-18 Set time**
WHEN set_time arrives, THE SYSTEM SHALL stamp later and backlogged shots with wall-clock time, and SHALL mark shots recorded before set_time as boot-relative.

**FW-19 Shot config**
WHEN set_shot_config arrives, THE SYSTEM SHALL validate version and CRC, apply it to `core/`, persist it in NVS, and restore it after reboot.

**FW-20 Status**
THE SYSTEM SHALL report the fields in protocol P-11 and SHALL update shot compute time and BLE queue depth per shot.

## Backlog
**FW-21 RAM then flash**
WHEN the link is slow, THE SYSTEM SHALL hold windows in RAM slots and spill the oldest to the flash backlog partition (capacity at least 117 windows) once more than RK_BACKLOG_SPILL_ABOVE wait; WHEN the link is absent, THE SYSTEM SHALL spill every window, so hits made with no phone survive a power-off; oldest sent first on reconnect.

**FW-22 Record format**
THE SYSTEM SHALL store backlog records with a version, shot id, length and CRC32; the CRC32 SHALL cover the sequence number, shot id, length and payload; records with a bad CRC SHALL be skipped and counted.
WHEN the backlog is scanned at boot, every slot that is not blank SHALL be either recovered intact or counted (torn or corrupt); a bad magic, an unknown version and a bad length count as corrupt. No single flipped bit SHALL make a record disappear uncounted or mark it acknowledged.

**FW-23 Flash discipline**
THE SYSTEM SHALL erase flash only while idle (no swing in progress, no unacked live window) and write one page at a time.

**FW-24 Storage interface**
THE SYSTEM SHALL access flash only through a storage interface, with a host fake whose bits clear only between erases (writes can only 1 to 0).

**FW-25 Reboot survival**
WHEN the racket reboots, THE SYSTEM SHALL recover the backlog and continue sending oldest first.

## Robustness, power, diag, OTA
**FW-26 Watchdog and brown-out**
THE SYSTEM SHALL run the task watchdog on sampling and pipeline tasks and handle brown-out; any reset SHALL record a reset reason in status.

**FW-27 Crash log**
WHEN the firmware crashes or resets abnormally, THE SYSTEM SHALL write a crash record (reason, task, PC, uptime) to NVS or RTC memory that `read_crash_log` returns.

**FW-28 Fast-spin reboot**
THE SYSTEM SHALL not reboot during a fast spin test; the root cause SHALL be found, fixed and written as an ADR before the firmware is declared done. (Needs robot arm or equivalent, see Q-FW2.)

**FW-29 Partition table**
THE SYSTEM SHALL ship a checked-in partition table with two OTA app slots, otadata, NVS, a backlog data partition and a coredump partition; sizes justified in an ADR.

**FW-30 Diag console**
THE SYSTEM SHALL provide a serial console with commands: status, raw dump, i2c scan, mic level, gyro range sweep, tap probe, reset-reason. No separate probe images exist.

**FW-31 Sleep and wake**
WHEN idle and still for the configured time, THE SYSTEM SHALL enter sleep and wake on IMU motion interrupt or button; current per state SHALL be measured and recorded in an ADR. (Finishes in Phase 4.)

**FW-32 OTA**
OTA SHALL be absent in Phase 1 except for its partition layout. It ships in Phase 4 complete (dual slot, SHA-256 or signature check, rollback on missing confirmation) or not at all.

**FW-33 Concurrency documentation**
THE SYSTEM SHALL document each task's priority, core, stack size and worst-case time in `firmware/docs/tasks.md`, and modules SHALL communicate only via typed queues/events, with no cross-module `volatile` globals.

## Testing
**FW-34 Host builds**
EVERY module except `drivers/*` SHALL build and run tests on the host with ASan and UBSan.

**FW-35 Replay**
THE SYSTEM SHALL test `pipeline` by replaying fixtures and comparing events with golden files.

**FW-36 Bench link test**
THE SYSTEM SHALL provide a `bleak` bench script that connects, receives hits, drops the link mid-window, reboots the racket and asserts every window arrives exactly once.

**FW-37 CI**
CI SHALL build the firmware image and run host tests, failing on any warning.

## Open questions (answered 2026-11-12)
Answers: `~/Projects/Hardware/Tennis-Buddee-reference/ANSWERS.md`. That folder (`old-repo/`, the handoff doc) and
`~/Projects/Hardware/Smart Racket Data/` are REFERENCE ONLY: read for behaviour, constants and test data; no code is
copied into this repo. Each algorithm is ported once into `core/` in C, with fixture tests and provenance in
`config.h`.

Q-FW1 (shot analysis): ANSWERED. Spec = old `ShotAnalyzer.swift` (+ `ShotMetrics`, `RacketEngine` gates; `shot.cpp`
as a second reading). Ported as `core/src/shot.c`; constants `RK_SHOT_*` in config.h, all "assumed". Recordings:
`room-2026-10-29` (22 labelled hits, IN-SAMPLE: the old rules were tuned on it, regression only) and
`indoor_fh_8` (8 forehands, held out). Provenance, stated in `rk/shot.h` and the summary: ball speed and spin
are estimates from racket motion, the 1.15 m swing radius is assumed, impact location is modelled from the roll
ratio, frame ringing and handle kick, and stroke accuracy is measured on `room-2026-10-29` with `indoor_fh_8`
held out (next check: Tennis Camera 10-29-26-1005).
Q-FW2 (fast-spin reboot): ANSWERED; the leading hypothesis is power delivery. Prime suspect: a loose battery/supply wire in the handle
browning out during a fast spin (old `main.cpp` IMU-watchdog comment, `robot/README.md`, handoff doc section 3
item 6; two club recordings also reboot). The old firmware logged no reset reason. Plan (task 23): (1) hand-spin
with the new crash log + reset reason (`firmware/bench/spin_test.py`): brown-out/power-on points at the supply,
panic/watchdog at firmware; (2) inspect, resolder or strain-relieve the battery and power-button wires, foam-wrap
the battery; (3) 10 min spin test, then a robot run as the final proof (arm access: ask Quentin).
Q-FW3 (taps): ANSWERED. Gestures = old `main.cpp` `tapStep` + the jolt detector in `tap.cpp`; ported as
`core/src/tap.c`, constants `RK_TAP_*` "assumed (old firmware)". Tap LOCATION (`tap.cpp` zones, `tap_classify`,
`TapSides.swift`) is a separate, later feature and does not block FW-12. Recordings: `taps/` (69 captures,
~5.8 kHz, low-g only, labelled by site). The gesture session on the new firmware (10 single, 10 double, 10 triple,
plus swings) completes acceptance.
Q-FW4 (flash): ANSWERED. 4 MB: the racket backup is exactly 4,194,304 bytes; partition table (ADR 0008) fits it.
