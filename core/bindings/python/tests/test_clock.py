"""The clock fit through the Python binding (capture spec CAP-17, CAP-21). The golden numbers are the exact bits the C
test (core/tests/test_clock.c) and the Swift test (core/bindings/swift/TBCoreTests) also check: one implementation."""

import struct

import pytest

import tb_core as core

H0 = 5_000_000_000_000


def golden_points() -> list[tuple[int, int]]:
    """Integer-only data, the same in C, Python and Swift: 300 s of 30 Hz packets, 37 ppm drift, delay >= 4 ms."""
    st, u, pts = 12345, 1000, []
    while u - 1000 < 300_000:
        st = (st * 1664525 + 1013904223) & 0xFFFFFFFF
        r16 = st >> 16
        q = (r16 * r16) >> 16
        q2 = (q * q) >> 16
        pts.append((u, H0 + u * 1_000_000 + u * 37 + 4_000_000 + q2 * 458))
        u += 33
    return pts


def bits(x: float) -> str:
    return struct.pack(">d", x).hex()


def test_the_golden_fit_has_the_same_bits_as_the_c_and_swift_tests():
    f = core.clock_fit(golden_points())
    assert (f.ref_uptime_ms, f.ref_host_ns, f.points_used, f.status) == (1000, 5001004038680, 147, "ok")
    assert bits(f.rate) == "3ff00026cc4d27c2"
    assert bits(f.drift_ppm) == "40428017225f3fa4"
    assert bits(f.residual_rms_s) == "3ec8915980000000"
    assert f.host_ns(301000) == 5301015138892


def test_the_fit_finds_the_planted_line_to_within_the_shortest_delay():
    f = core.clock_fit(golden_points())
    assert f.drift_ppm == pytest.approx(37.0, abs=0.01)
    truth_at_start = H0 + 1000 * 1_000_000 + 1000 * 37 + 4_000_000  # the line plus the shortest delay
    assert abs(f.host_ns(1000) - truth_at_start) < 5_000  # within 5 microseconds


def test_errors_come_through_with_their_names():
    pts = golden_points()
    with pytest.raises(core.CoreError) as short:
        core.clock_fit(pts[:600])  # 20 s
    assert short.value.code == "ERR_NOT_READY"
    jumped = [(u, h + (80_000_000 if i > len(pts) // 2 else 0)) for i, (u, h) in enumerate(pts)]
    with pytest.raises(core.CoreError) as scattered:
        core.clock_fit(jumped)
    assert scattered.value.code == "ERR_NO_DATA"
    with pytest.raises(core.CoreError) as backwards:
        core.clock_fit(pts[:100] + [(500, 1)] + pts[100:])
    assert backwards.value.code == "ERR_ARG"
