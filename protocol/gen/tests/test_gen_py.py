"""Generated Python round-trips and matches C bytes (requirements P-2, P-10)."""

import importlib.util
import math
import struct
import sys

import pytest
from hypothesis import given, strategies as st

from tb_protogen import gen_py
from tb_protogen.model import build
from test_validate import BASE


@pytest.fixture(scope="module")
def tb(tmp_path_factory):
    out = tmp_path_factory.mktemp("py")
    for rel, text in gen_py.emit(build(BASE, "0" * 64)).items():
        p = out / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
    spec = importlib.util.spec_from_file_location("tb_proto_test", out / "tb_proto/__init__.py")
    mod = importlib.util.module_from_spec(spec)
    sys.modules["tb_proto_test"] = mod
    spec.loader.exec_module(mod)
    return mod


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def test_matches_c_golden_bytes(tb):
    # Same values and expected bytes as protocol/gen/tests/c_roundtrip.c.
    m = tb.Shot(shot_id=0xDEADBEEF, stroke=tb.Stroke.BACKHAND, speed=31.4,
                sweet=tb.ShotSweetPresent(is_sweet=True))
    assert m.encode() == bytes([0x01, 0xEF, 0xBE, 0xAD, 0xDE, 0x01, 0x44, 0x0C, 0x01, 0x01])
    assert tb.Shot(sweet=tb.ShotSweetAbsent()).encode() == bytes([1, 0, 0, 0, 0, 0, 0, 0, 0])


def test_decode_gives_si_floats(tb):
    m = tb.Shot.decode(bytes([0x01, 0xEF, 0xBE, 0xAD, 0xDE, 0x01, 0x44, 0x0C, 0x01, 0x01]))
    assert m.speed == f32(f32(3140.0) * f32(0.01))  # bit-equal to the C getter
    assert isinstance(m.sweet, tb.ShotSweetPresent) and m.sweet.is_sweet
    assert tb.decode_any(m.encode()) == m


@pytest.mark.parametrize("buf,code", [
    (b"", "ERR_SHORT"),
    (bytes([1, 0, 0, 0]), "ERR_SHORT"),
    (bytes([1, 0, 0, 0, 0, 0, 0, 0, 0, 0]), "ERR_LONG"),
    (bytes([2, 0, 0, 0, 0, 0, 0, 0, 0]), "ERR_ID"),
    (bytes([1, 0, 0, 0, 0, 9, 0, 0, 0]), "ERR_ENUM"),
    (bytes([1, 0, 0, 0, 0, 0, 0, 0, 7]), "ERR_TAG"),
    (bytes([1, 0, 0, 0, 0, 0, 0, 0, 1, 2]), "ERR_BOOL"),
])
def test_rejections(tb, buf, code):
    with pytest.raises(tb.ProtoError) as e:
        tb.Shot.decode(buf)
    assert e.value.code == code


def test_encode_rejections(tb):
    for bad, code in [(tb.Shot(speed=1000.0), "ERR_RANGE"), (tb.Shot(speed=math.nan), "ERR_RANGE"),
                      (tb.Shot(stroke=7), "ERR_ENUM"), (tb.Chunk(scale=1.0, samples=[tb.Vec3()] * 10), "ERR_COUNT")]:
        with pytest.raises(tb.ProtoError) as e:
            bad.encode()
        assert e.value.code == code


@given(st.binary(min_size=0, max_size=80))
def test_decode_never_crashes_on_junk(tb, buf):
    try:
        m = tb.decode_any(buf)
    except tb.ProtoError:
        return
    assert m.encode() == buf  # anything that decodes re-encodes to the same bytes


@given(shot_id=st.integers(0, 2**32 - 1), stroke=st.sampled_from([0, 1]),
       speed=st.floats(-327.0, 327.0), sweet=st.one_of(st.none(), st.booleans()))
def test_shot_roundtrip(tb, shot_id, stroke, speed, sweet):
    v = tb.ShotSweetAbsent() if sweet is None else tb.ShotSweetPresent(is_sweet=sweet)
    m = tb.Shot(shot_id=shot_id, stroke=tb.Stroke(stroke), speed=speed, sweet=v)
    d = tb.Shot.decode(m.encode())
    assert (d.shot_id, d.stroke, d.sweet) == (shot_id, stroke, v)
    # half a count, plus float32 rounding of the decoded value (2^-23 relative, doubled for the quantise step)
    assert abs(d.speed - speed) <= 0.005 + abs(speed) * 2**-22
    assert tb.Shot.decode(d.encode()) == d  # decoded values are fixed points


@given(scale=st.floats(1e-4, 1.0), raw=st.lists(st.tuples(*[st.integers(-32768, 32767)] * 3), max_size=9))
def test_chunk_roundtrip_by_bytes(tb, scale, raw):
    buf = struct.pack("<Bf B", 2, scale, len(raw)) + b"".join(struct.pack("<hhh", *t) for t in raw)
    m = tb.Chunk.decode(buf)
    assert m.scale == f32(scale)
    assert m.encode() == buf
