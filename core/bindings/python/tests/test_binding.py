"""core/ through the Python binding gives the same answers as the C tests (requirement C-12)."""

import math
import struct

import pytest

import tb_core as core

G = 9.80665


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def pinned():
    return core.scales_from_codes(core.config.ACCEL_FS_CODE, core.config.GYRO_FS_CODE, core.config.HIGHG_FS_CODE)


def test_scales_match_c_unit_test():
    s = pinned()
    assert 32767 * s.gyro_rads_per_count == pytest.approx(40.0326, abs=1e-3)   # ~2293.7 dps
    assert 32767 * s.accel_mps2_per_count == pytest.approx(156.81, abs=0.01)
    assert 32767 * s.highg_mps2_per_count == pytest.approx(3347.3, abs=0.1)
    # bit-equal to C's float32 expression a * 0.001f * g
    assert s.accel_mps2_per_count == f32(f32(f32(0.488) * f32(0.001)) * f32(G))


@pytest.mark.parametrize("codes", [(3, 0, 4), (3, 5, 4), (3, 7, 4), (4, 4, 4), (3, 4, 5)])
def test_refused_codes(codes):
    with pytest.raises(core.CoreError) as e:
        core.scales_from_codes(*codes)
    assert e.value.code == "ERR_RANGE_CODE"


def test_raw_to_si():
    s = core.sample_from_raw([2049, -2049, 32767, 0, -32768, 1000, 96, -96, 32767], pinned())
    assert s.ax == pytest.approx(G, abs=0.01) and s.ay == pytest.approx(-G, abs=0.01)
    assert s.gy == pytest.approx(-40.0336, abs=0.01)


def test_frame_default_and_refusal():
    f = core.Frame()
    assert f.apply((0, 1, 0)) == (-1, 0, 0)
    assert f.sample(range(1, 10)) == (-2, -1, -3, -5, -4, -6, -8, -7, -9)
    with pytest.raises(core.CoreError, match="ERR_NOT_ROTATION"):
        core.Frame((0, -1, 0, -1, 0, 0, 0, 0, 1))  # reflection


def test_orient_converges_like_c():
    o = core.Orient()
    assert o.update((0, 0, G), (0, 0, 0), 0.001) is True
    tilted = (0, G * 0.8660254, G * 0.5)
    for _ in range(5000):
        o.update(tilted, (0, 0, 0), 0.001)
    up = o.up()
    cos = sum(a * b for a, b in zip(up, tilted)) / G
    assert math.degrees(math.acos(min(1.0, cos))) < 0.5
    with pytest.raises(core.CoreError, match="ERR_DT"):
        o.update(tilted, (0, 0, 0), 0.0)


def trace(rate, hit, step_g, i):
    hz = G + step_g * G if hit and hit <= i < hit + 5 else G
    return (0, 0, 0, 0, 0, rate, 0, 0, hz)


def test_impact_highg_like_c():
    d = core.ImpactDetector()
    events = [e for i in range(1, 1000) if (e := d.feed(i, trace(10.0, 500, 15.0, i)))]
    assert len(events) == 1 and events[0].sample_index == 500 and events[0].detector == "highg_jump"
    quiet = core.ImpactDetector()
    assert not [e for i in range(1, 1000) if (e := quiet.feed(i, trace(1.0, 500, 15.0, i)))]


def test_impact_late_mic_like_c():
    d = core.ImpactDetector()
    for i in range(1, 512):  # 3 rad/s: a block, above the mic swing gate
        assert d.feed(i, trace(3.0, 500, 5.0, i)) is None
    ev = d.mic(512)
    assert ev == core.Impact(500, "mic_confirmed", pytest.approx(5 * G, rel=1e-5))


def test_window_extract_and_lossless_pack():
    sc = pinned()
    h = core.History()

    def raw(i, c):
        return ((i * 7919 + c * 104729) % 60001) - 30000

    for i in range(600):
        if 300 <= i < 310:
            continue
        h.push(i, core.sample_from_raw([raw(i, c) for c in range(9)], sc))
    with pytest.raises(core.CoreError, match="ERR_NOT_READY"):
        h.extract(600, sc)
    w = h.extract(500, sc)
    assert (w.first_index, len(w.samples), w.missing) == (116, 448, 10)
    packed, clamped = h.pack_last(sc)
    assert clamped == 0
    for k in range(448):
        i = w.first_index + k
        expect = [0] * 9 if 300 <= i < 310 else [raw(i, c) for c in range(9)]
        assert packed[k] == expect


def test_crc32_matches_check_value_and_zlib():
    import zlib
    assert core.crc32(b"123456789") == 0xCBF43926
    blob = bytes(range(256)) * 33
    assert core.crc32(blob) == zlib.crc32(blob)


def test_config_view_matches_binding():
    assert core.config.WINDOW_SAMPLES == core.History.WINDOW_SAMPLES == 448
    assert core.core_version() == 0x000100
