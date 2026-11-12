"""Schema validator tests (requirements P-1, P-3, P-4, P-12): one failing case per rule."""

import copy

import pytest

from tb_protogen.load import DuplicateKeyError, load_text
from tb_protogen.validate import SchemaError, max_size, validate

BASE = {
    "protocol": {"major": 2, "minor": 0},
    "mtu_payload": 182,
    "units": ["m/s", "m/s2", "m/s2/count"],
    "gatt": {"characteristics": {"shots": {"uuid": "a"}, "control": {"uuid": "b"}}},
    "enums": {"Stroke": {"type": "u8", "values": {"forehand": 0, "backhand": 1}}},
    "structs": {"Vec3": {"fields": [
        {"name": "x", "type": "i16", "unit": "m/s2", "scale_field": "scale"},
        {"name": "y", "type": "i16", "unit": "m/s2", "scale_field": "scale"},
        {"name": "z", "type": "i16", "unit": "m/s2", "scale_field": "scale"},
    ]}},
    "messages": {
        "Shot": {"id": 1, "characteristic": "shots", "fields": [
            {"name": "shot_id", "type": "u32", "unit": "none"},
            {"name": "stroke", "type": "Stroke"},
            {"name": "speed", "type": "i16", "unit": "m/s", "scale": 0.01},
            {"name": "sweet", "variant": {"cases": {
                "absent": {"tag": 0, "fields": []},
                "present": {"tag": 1, "fields": [{"name": "is_sweet", "type": "bool"}]},
            }}},
        ]},
        "Chunk": {"id": 2, "characteristic": "shots", "fields": [
            {"name": "scale", "type": "f32", "unit": "m/s2/count"},
            {"name": "samples", "type": "Vec3", "max_count": 9},
        ]},
    },
}


def errors_of(schema) -> list[str]:
    try:
        validate(schema)
    except SchemaError as e:
        return e.errors
    return []


def mutate(fn):
    s = copy.deepcopy(BASE)
    fn(s)
    return errors_of(s)


def test_base_schema_is_valid():
    assert errors_of(BASE) == []


def test_sizes():
    assert max_size(BASE, "Shot") == 1 + 4 + 1 + 2 + (1 + 1)
    assert max_size(BASE, "Chunk") == 1 + 4 + 1 + 9 * 6


def fields(s, msg):
    return s["messages"][msg]["fields"]


@pytest.mark.parametrize("name,fn,expected", [
    ("duplicate id", lambda s: s["messages"]["Chunk"].update(id=1), "duplicate id"),
    ("id out of range", lambda s: s["messages"]["Chunk"].update(id=0), "id must be 1..255"),
    ("missing unit", lambda s: fields(s, "Shot")[0].pop("unit"), "missing unit"),
    ("unknown unit", lambda s: fields(s, "Shot")[2].update(unit="km/h"), "not in the schema's units"),
    ("int without scale", lambda s: fields(s, "Shot")[2].pop("scale"), "needs scale or scale_field"),
    ("scale on f32", lambda s: fields(s, "Chunk")[0].update(scale=2.0), "only integer fields"),
    ("explicit offset", lambda s: fields(s, "Shot")[0].update(offset=4), "explicit offsets"),
    ("flag-dependent field", lambda s: fields(s, "Shot")[2].update(when="gyro_4000"), "conditional key"),
    ("unknown key", lambda s: fields(s, "Shot")[0].update(colour=1), "unknown key"),
    ("unknown type", lambda s: fields(s, "Shot")[0].update(type="u24"), "unknown type"),
    ("duplicate field", lambda s: fields(s, "Shot").append(dict(fields(s, "Shot")[0])), "duplicate field"),
    ("too large", lambda s: fields(s, "Chunk")[1].update(max_count=40), "exceeds mtu_payload"),
    ("scale_field missing", lambda s: fields(s, "Chunk").pop(0), "scale_field 'scale' must name"),
    ("scale_field after use", lambda s: fields(s, "Chunk").reverse(), "decoded earlier"),
    ("scale_field wrong unit", lambda s: fields(s, "Chunk")[0].update(unit="m/s"), "unit must be"),
    ("duplicate enum value", lambda s: s["enums"]["Stroke"]["values"].update(backhand=0), "duplicate value"),
    ("enum value too big", lambda s: s["enums"]["Stroke"]["values"].update(serve=300), "does not fit"),
    ("variant tag clash", lambda s: fields(s, "Shot")[3]["variant"]["cases"]["present"].update(tag=0),
     "tags must be unique"),
    ("bad characteristic", lambda s: s["messages"]["Shot"].update(characteristic="raw"), "not in gatt"),
    ("unknown top key", lambda s: s.update(legacy_modes=[1]), "unknown top-level key"),
    ("struct not fixed", lambda s: s["structs"]["Vec3"]["fields"][0].update(max_count=2), "fixed size"),
    ("scaled u64", lambda s: fields(s, "Shot")[0].update(type="u64", unit="m/s", scale=0.5), "u64 fields"),
    ("handshake unknown message", lambda s: s.update(handshake={"message": "Nope", "major_field": "a",
                                                                "minor_field": "b"}), "handshake: unknown"),
    ("handshake wrong field type", lambda s: s.update(handshake={"message": "Shot", "major_field": "shot_id",
                                                                 "minor_field": "shot_id"}), "top-level u8"),
])
def test_each_rule_rejects(name, fn, expected):
    errs = mutate(fn)
    assert any(expected in e for e in errs), (name, errs)


def test_scale_one_keeps_exact_integer():
    from tb_protogen.model import build
    s = copy.deepcopy(BASE)
    s["units"].append("ms")
    fields(s, "Shot").append({"name": "unix_ms", "type": "u64", "unit": "ms", "scale": 1})
    f = build(s, "0" * 64).messages[0].fields[-1]
    assert f.is_physical and not f.is_scaled


def test_duplicate_yaml_key_is_rejected():
    with pytest.raises(DuplicateKeyError, match="duplicate key 'Shot'"):
        load_text("messages:\n  Shot: {id: 1}\n  Shot: {id: 2}\n")
