"""Firmware task 17 groundwork: every binding states the same GATT layout as the schema (P-2: generated, never
hand-copied). The racket (C, NimBLE), the bench client (Python, bleak), the app (Swift) and the web (TS) must
find the same service and characteristics."""

import pathlib
import re
import uuid

import yaml

ROOT = pathlib.Path(__file__).resolve().parents[2]
GEN = ROOT / "protocol" / "generated"
SCHEMA = yaml.safe_load((ROOT / "protocol" / "racket.proto.yaml").read_text())
GATT = SCHEMA["gatt"]
MESSAGES = {m["id"]: m["characteristic"] for m in SCHEMA["messages"].values()}


def test_python_binding():
    import tb_proto

    assert tb_proto.GATT_SERVICE_UUID == GATT["service_uuid"]
    assert {n: (u, list(p)) for n, (u, p) in tb_proto.GATT_CHARACTERISTICS.items()} == {
        n: (c["uuid"], c["properties"]) for n, c in GATT["characteristics"].items()}
    assert tb_proto.MESSAGE_CHARACTERISTIC == MESSAGES


def _c_bytes(header: str, name: str) -> bytes:
    m = re.search(rf"#define {name} (.+)", header)
    return bytes(int(x, 16) for x in m.group(1).split(","))


def test_c_binding_strings_bytes_and_routing():
    h = (GEN / "c" / "include" / "tb_proto" / "tb_proto.h").read_text()
    assert f'#define TB_GATT_SERVICE_UUID "{GATT["service_uuid"]}"' in h
    # little-endian bytes are the UUID reversed (NimBLE BLE_UUID128_INIT order)
    assert _c_bytes(h, "TB_GATT_SERVICE_UUID128") == uuid.UUID(GATT["service_uuid"]).bytes[::-1]
    for n, c in GATT["characteristics"].items():
        N = n.upper()
        assert f'#define TB_GATT_{N}_UUID "{c["uuid"]}"' in h
        assert _c_bytes(h, f"TB_GATT_{N}_UUID128") == uuid.UUID(c["uuid"]).bytes[::-1]
        props = re.search(rf"#define TB_GATT_{N}_PROPS \((.+)\)", h).group(1)
        assert sorted(p.strip().removeprefix("TB_GATT_PROP_").lower() for p in props.split("|")) == sorted(
            c["properties"])
    routes = dict(re.findall(r"case 0x([0-9a-f]{2}): return TB_CHAR_(\w+);", h))
    assert {int(k, 16): v.lower() for k, v in routes.items()} == MESSAGES


def test_swift_and_ts_bindings():
    sw = (GEN / "swift" / "TBProtocol" / "TBProtocol.swift").read_text()
    ts = (GEN / "ts" / "tb_proto.ts").read_text()
    for text in (sw, ts):
        assert GATT["service_uuid"] in text
        for c in GATT["characteristics"].values():
            assert c["uuid"] in text
    sw_routes = dict(re.findall(r'0x([0-9a-f]{2}): "(\w+)"', sw.split("messageCharacteristic")[1]))
    assert {int(k, 16): v for k, v in sw_routes.items()} == MESSAGES
    ts_routes = re.search(r"MESSAGE_CHARACTERISTIC[^=]*= \{(.*?)\};", ts).group(1)
    assert len(re.findall(r'"\w+"', ts_routes)) == len(MESSAGES)


def test_uuids_are_distinct_and_valid():
    all_uuids = [GATT["service_uuid"], *(c["uuid"] for c in GATT["characteristics"].values())]
    assert len(set(all_uuids)) == len(all_uuids)
    for u in all_uuids:
        uuid.UUID(u)
