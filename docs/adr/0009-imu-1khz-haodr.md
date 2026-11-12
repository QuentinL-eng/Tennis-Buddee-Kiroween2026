# 0009. IMU runs at exactly 1000 Hz in high-accuracy ODR mode

Status: accepted (2026-11-11). Verified on the racket (MAC ac:27:6e:fa:e3:5c).

## Context
The brief and `config.h` say 1 kHz. In the LSM6DSV320X's high-performance mode the nearest ODR is 960 Hz
(DS14623 Rev 3, Tables 54 and 57); timestamps assuming 1000 Hz would then be 4% off. Exactly 1000 Hz exists only in
high-accuracy ODR (HAODR) mode with `HAODR_SEL = 01` (Table 22), which must be enabled while powered down. HAODR
costs about 20 uA more (datasheet note).

## Decision
`OP_MODE = 001` (HAODR) and ODR code `1001` on accel and gyro, `HAODR_CFG = 01`, all written in power-down and read
back (`lsm6dsv320x.c`). The high-g channel follows the HAODR set.

## Consequences
First bench run, racket lying still, every configuration register read back as written:
- low-g |a| = 9.71-9.74 m/s2 (0.9% under g; the low-g zero-g offset spec is +-12 mg);
- gyro |w| = 0.004-0.006 rad/s at rest (bias, removed by calibration);
- high-g |h| = 7.7-8.2 m/s2 at 1 g, within its +-1.5 g zero-g offset spec; the high-g channel is for 10-300 g
  impacts, and its offset is fitted by the "hold still" calibration (Phase 2).
The real sample interval still has to be measured from FIFO timestamps (firmware task 11).
