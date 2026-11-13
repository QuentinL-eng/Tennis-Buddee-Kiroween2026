"""Property-based tests of core/ through the Python binding (core design: Correctness properties 1-5).

Hypothesis profiles: "ci" (default, derandomized so CI is repeatable) and "explore" (HYPOTHESIS_PROFILE=explore:
many more random examples, for hunting by hand).
"""

import math
import os
import random

import pytest
from hypothesis import assume, event as hyp_event, given, settings, strategies as st

import tb_core as core
from tb_core import config as cfg

settings.register_profile("ci", max_examples=150, deadline=None, derandomize=True)
settings.register_profile("explore", max_examples=3000, deadline=None)
settings.load_profile(os.environ.get("HYPOTHESIS_PROFILE", "ci"))

G = cfg.STANDARD_GRAVITY
ACCEL_MAX = 15.9 * G                                   # inside the +-16 g clip point
GYRO_MAX = cfg.GYRO_RANGE_DPS * cfg.DEG_TO_RAD         # +-2000 dps
HIGHG_MAX = 320 * G

finite = dict(allow_nan=False, allow_infinity=False)
vec = lambda m: st.tuples(*[st.floats(-m, m, **finite)] * 3)  # noqa: E731


# ---- Property 1: orientation stays a unit quaternion (C-5) ---------------------------------------------------------
step = st.tuples(st.one_of(vec(ACCEL_MAX), st.just((0.0, 0.0, 0.0)), vec(1e-6)), vec(GYRO_MAX),
                 st.one_of(st.just(0.001), st.floats(1e-5, 0.2, **finite)))


@given(st.lists(step, min_size=1, max_size=400))
def test_orientation_stays_unit(steps):
    o = core.Orient()
    for accel, gyro, dt in steps:
        o.update(accel, gyro, dt)
        n = math.sqrt(sum(c * c for c in o.q))
        assert math.isfinite(n) and abs(n - 1.0) <= 1e-5, (accel, gyro, dt, o.q)


# ---- Property 2: only rotations are accepted as the frame matrix (C-6) ----------------------------------------------
def quat_matrix(w, x, y, z):
    n = math.sqrt(w * w + x * x + y * y + z * z)
    w, x, y, z = w / n, x / n, y / n, z / n
    return [1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y),
            2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x),
            2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)]


def rotation_error(m):
    r = [m[0:3], m[3:6], m[6:9]]
    ortho = max(abs(sum(r[i][k] * r[j][k] for k in range(3)) - (i == j)) for i in range(3) for j in range(3))
    det = (r[0][0] * (r[1][1] * r[2][2] - r[1][2] * r[2][1]) - r[0][1] * (r[1][0] * r[2][2] - r[1][2] * r[2][0])
           + r[0][2] * (r[1][0] * r[2][1] - r[1][1] * r[2][0]))
    return max(ortho, abs(det - 1.0))


unit = st.floats(-1, 1, **finite)
matrices = st.one_of(
    st.tuples(unit, unit, unit, unit).filter(lambda q: sum(c * c for c in q) > 1e-3).map(lambda q: quat_matrix(*q)),
    st.tuples(unit, unit, unit, unit, st.integers(0, 8), st.floats(-0.05, 0.05, **finite))
      .filter(lambda t: sum(c * c for c in t[:4]) > 1e-3)
      .map(lambda t: [v + (t[5] if i == t[4] else 0.0) for i, v in enumerate(quat_matrix(*t[:4]))]),
    st.tuples(unit, unit, unit, unit).filter(lambda q: sum(c * c for c in q) > 1e-3)
      .map(lambda q: [-v if i < 3 else v for i, v in enumerate(quat_matrix(*q))]),   # a reflection, det -1
    st.lists(st.floats(-2, 2, **finite), min_size=9, max_size=9),
)


@given(matrices)
def test_matrix_accepted_iff_rotation(m):
    err = rotation_error(m)
    assume(abs(err - cfg.ROTATION_TOLERANCE) > 2e-4)  # float32 vs float64 at the boundary decides nothing
    try:
        core.Frame(m)
        accepted = True
    except core.CoreError:
        accepted = False
    assert accepted == (err <= cfg.ROTATION_TOLERANCE), (err, m)


# ---- Property 3: config values stay in range (C-2, C-3) ------------------------------------------------------------
POSITIVE_UNITS = {"samples", "ms", "Hz", "bytes", "records", "words", "taps", "s", "m", "cm", "1/s", "mg/LSB",
                  "mdps/LSB", "g", "dps", "ohm", "counts"}
PROVENANCES = {"measured", "fitted", "assumed", "datasheet", "derived", "defined"}
# rad/s constants that describe the ball, not the racket: computed from brush speed / ball radius, so they may exceed
# what the gyro can measure (shot.c: spin_rads = gain * brush / radius)
BALL_RATES = {"SHOT_FLAT_SPIN_RADS"}


def values(v):
    return list(v) if isinstance(v, tuple) else [v]


@pytest.mark.parametrize("name", sorted(cfg.PROVENANCE))
def test_config_ranges(name):
    p, v = cfg.PROVENANCE[name], getattr(cfg, name)
    assert p.provenance in PROVENANCES and p.unit and p.source, name
    for x in values(v):
        assert isinstance(x, (int, float)) and math.isfinite(x), name
        if p.unit in POSITIVE_UNITS and not name.endswith("_BY_CODE"):
            assert x > 0, f"{name} = {x} {p.unit} must be positive"
        if p.unit == "m/s2":
            assert 0 < x <= HIGHG_MAX, f"{name} = {x} m/s2 is outside (0, high-g full scale]"
        if p.unit == "rad/s":
            assert x > 0, name
            if name not in BALL_RATES:  # a racket rotation threshold the gyro must be able to reach
                assert x <= GYRO_MAX, f"{name} = {x} rad/s is above the gyro full scale ({GYRO_MAX:.1f})"
        if p.unit == "GPIO":
            assert 0 <= x <= 21, f"{name} = {x}: the ESP32-C3 has GPIO 0-21"
        if p.unit in ("code", "flag", "shift", "addr"):
            assert x >= 0 and float(x).is_integer(), name
        if name.endswith("TOLERANCE"):
            assert 0 < x < 0.1, name
    if name == "DEFAULT_SENSOR_TO_RACKET":
        core.Frame(v)  # must itself be a rotation (Property 2)


def test_config_relations():
    assert cfg.WINDOW_SAMPLES == cfg.WINDOW_PRE_SAMPLES + cfg.WINDOW_POST_SAMPLES
    assert cfg.SAMPLE_RATE_HZ == 1000
    assert cfg.GYRO_RANGE_DPS == 2000  # FW-3: never the +-4000 the old firmware flagged


# ---- Property 4: packing loses at most half a count (C-11) ----------------------------------------------------------
@given(seed=st.integers(0, 2**32 - 1), spikes=st.lists(st.tuples(st.integers(0, cfg.WINDOW_SAMPLES - 1),
       st.integers(0, 8), st.sampled_from([-1.0, 1.0])), max_size=6))
def test_pack_error_within_half_count(seed, spikes):
    sc = core.scales_from_codes(cfg.ACCEL_FS_CODE, cfg.GYRO_FS_CODE, cfg.HIGHG_FS_CODE)
    lim = [ACCEL_MAX] * 3 + [GYRO_MAX] * 3 + [HIGHG_MAX] * 3
    step = [sc.accel_mps2_per_count] * 3 + [sc.gyro_rads_per_count] * 3 + [sc.highg_mps2_per_count] * 3
    rng = random.Random(seed)
    rows = [[rng.uniform(-l, l) for l in lim] for _ in range(cfg.WINDOW_SAMPLES)]
    for i, ch, sign in spikes:
        rows[i][ch] = sign * lim[ch]  # values at the edge of the range
    h = core.History()
    for i, r in enumerate(rows):
        h.push(i, r)
    w = h.extract(cfg.WINDOW_PRE_SAMPLES, sc)
    counts, clamped = h.pack_last(sc)
    assert clamped == 0 and w.missing == 0
    for s, c in zip(w.samples, counts):
        for ch in range(9):
            assert abs(c[ch] * step[ch] - s[ch]) <= step[ch] * 0.5 * (1 + 1e-5) + abs(s[ch]) * 2**-22, (ch, s[ch], c[ch])


# ---- Property 5: one impact per refractory period (C-7, C-8) --------------------------------------------------------
# A burst: wait `gap` samples (often near the refractory length), spin at `rate`, then a high-g step of `step_g`,
# optionally with a mic trigger `mic_off` samples from the step (either side, like a late or early audio report).
burst = st.tuples(st.one_of(st.integers(1, 30), st.integers(80, 130), st.integers(130, 600)),
                  st.sampled_from([0.0, 3.0, 10.0, GYRO_MAX]),
                  st.one_of(st.floats(3.5, 9.0, **finite), st.floats(10.5, 30.0, **finite), st.just(0.0)),
                  st.one_of(st.none(), st.integers(-25, 25)))


@given(st.lists(burst, min_size=1, max_size=25))
def test_impacts_respect_refractory(bursts):
    rate_at, step_at, mic_at, t = {}, {}, set(), 400
    for gap, rate, step_g, mic_off in bursts:
        t += gap
        for k in range(t - 300, t + 1):
            rate_at[k] = rate  # the swing (or stillness) leading into this burst
        if step_g:
            step_at[t] = step_g
        if mic_off is not None:
            mic_at.add(t + mic_off)
        t += 1
    det, impacts = core.ImpactDetector(), []
    for i in range(1, t + 60):
        hz = G + step_at.get(i, 0.0) * G
        ev = det.feed(i, (0, 0, G, 0, 0, rate_at.get(i, 0.0), 0, 0, hz))
        if ev:
            impacts.append(ev.sample_index)
        if i in mic_at and (ev := det.mic(i)):
            impacts.append(ev.sample_index)
    hyp_event(f"impacts: {min(len(impacts), 3)}{'+' if len(impacts) >= 3 else ''}")  # proof the property is not vacuous
    gaps = [b - a for a, b in zip(impacts, impacts[1:])]
    assert all(g >= cfg.IMPACT_REFRACTORY_SAMPLES for g in gaps), impacts
