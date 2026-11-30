"""Capture design Property 1: the clock fit recovers a known line, whatever the offset, the drift and the delay noise."""

from hypothesis import given, settings, strategies as st

import tb_core as core

FIRST_UPTIME_MS = 1000


@st.composite
def sessions(draw):
    """A racket-to-phone packet stream: offset, drift up to 100 ppm, delays that are never negative."""
    offset_ns = draw(st.integers(-10**12, 10**13))
    drift_ppm = draw(st.integers(-100, 100))
    base_ns = draw(st.integers(0, 15_000_000))        # the shortest delivery delay
    tail_ns = draw(st.integers(0, 60_000_000))        # how much slower the slow packets are
    seed = draw(st.integers(1, 2**31))
    seconds = draw(st.integers(80, 400))
    return offset_ns, drift_ppm, base_ns, tail_ns, seed, seconds


def build(offset_ns, drift_ppm, base_ns, tail_ns, seed, seconds):
    state, u, pts = seed, FIRST_UPTIME_MS, []
    while u - FIRST_UPTIME_MS < seconds * 1000:
        state = (state * 1664525 + 1013904223) & 0xFFFFFFFF
        r = (state >> 16) / 65536.0
        delay = base_ns + int(tail_ns * r * r * r)
        pts.append((u, offset_ns + u * 1_000_000 + u * drift_ppm + delay))
        u += 33
    return pts


@settings(max_examples=60, deadline=None)
@given(sessions())
def test_the_planted_line_is_recovered(s):
    offset_ns, drift_ppm, base_ns, tail_ns, seed, seconds = s
    f = core.clock_fit(build(*s))
    assert abs(f.drift_ppm - drift_ppm) < 5.0
    for u in (FIRST_UPTIME_MS, FIRST_UPTIME_MS + seconds * 500, FIRST_UPTIME_MS + seconds * 1000):
        truth = offset_ns + u * 1_000_000 + u * drift_ppm + base_ns
        # the fastest packets still carry a little of the tail: a few ms at most, never below the line
        assert -100_000 <= f.host_ns(u) - truth <= 6_000_000
