# 0004. Gyro full scale pinned at ±2000 dps; scales come from sensitivity, not range

Status: accepted (2026-11-11). Open item: bench-verify FS_G = 101.

## Context
- Old notes: on this chip FS_G codes 0x05-0x07 "repeat ±2000", while the old firmware flagged ±4000 and its data
  read 2x high.
- Datasheet DS14623 Rev 3 (CTRL6, Table 65): FS_G = 101 selects ±4000 dps, and the full scale must be set
  "when the gyroscope is in power-down mode". The old firmware changed the range while the sensor ran, which
  the datasheet forbids; that may be why ±4000 never took effect.
- Datasheet Table 3: sensitivity at ±2000 dps is 70 mdps/LSB, so the real clip point is 32767 × 70 mdps ≈ 2294 dps,
  not 2000. Likewise ±16 g is 0.488 mg/LSB (≈15.99 g) and ±320 g is 10.417 mg/LSB (≈341 g).

## Decision
1. Pin FS_G = 100 (±2000 dps), as the build brief requires. `rk_units` refuses codes 000 and 101-111, so no code
   path can claim ±4000 until a bench test proves it.
2. Every scale (SI per count) is the datasheet sensitivity, never range / 32767. Packing a window with the
   sensitivity reproduces the sensor's raw counts exactly, so the int16 window is lossless and never clips a
   reading the sensor itself did not clip.

## Consequences
- Bench test to schedule (firmware diag "gyro range sweep"): power the gyro down, set FS_G = 101, read back, spin,
  and compare against ±2000 data. If ±4000 works it would remove gyro saturation on fast swings; adopting it is a
  new ADR, not an edit here.
- The ±0.3% sensitivity tolerance is left for calibration to fit.
