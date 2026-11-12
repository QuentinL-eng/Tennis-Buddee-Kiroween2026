# 0005. Orientation filter: predict-then-correct complementary filter

Status: accepted (2026-11-11). Open item: check the gain and gate on real fixtures (core task 12).

## Context
The spec proposed comparing Madgwick and Mahony and keeping the better one. Building both only to delete one
would add dead code, and no real gravity fixture exists yet to compare them on.

## Decision
One filter, `core/src/orient.c`: a Mahony-style complementary filter without the integral term.
- Exact quaternion step `q <- q * exp(w dt / 2)`, so ~2300 dps swings (40 rad/s, 0.04 rad per sample) integrate
  without first-order error.
- Predict, then correct: integrate the gyro to the current sample, then compare that sample's gravity with the
  predicted up. The other order compares against the previous attitude; at 40 rad/s that biased the rate by
  Kp × 0.04 rad/s (synthetic test: 0.9 deg error after 10 rad of roll, now < 0.05 deg).
- Gravity is used only when |a| is within 0.1 g of 1 g, so swing loads never pull the estimate.
- dt comes from sample timestamps; a step over 50 ms is a gap and restarts from gravity (yaw 0).
- Kp = 2 /s, gate and max dt are `assumed` in `config.h`.

## Consequences
No measured comparison with Madgwick was made; if fixtures show drift or lag problems, revisit in a new ADR.
Yaw is unobservable without a magnetometer and drifts with gyro bias; consumers must use relative yaw within a
swing only.
