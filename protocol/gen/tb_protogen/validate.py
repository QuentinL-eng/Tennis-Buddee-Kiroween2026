"""Validate a protocol schema (requirements P-1, P-3, P-4, P-12).

Rules enforced:
- known top-level keys; protocol major/minor; GATT characteristics declared once;
- unique message ids (1..255), unique names, unique enum values that fit their type;
- every numeric field states a unit (`none` for ids and counters);
- an integer field with a physical unit states `scale` or `scale_field` (an f32 field decoded before it);
- fields are packed in order: `offset` is rejected, so offsets cannot overlap;
- no flag-dependent decoding: conditional keys are rejected, only typed `variant`s may branch;
- the largest encoding of each message (1-byte id + fields) fits `mtu_payload`.
"""

from __future__ import annotations

import re

PRIMS = {"u8": 1, "u16": 2, "u32": 4, "u64": 8, "i8": 1, "i16": 2, "i32": 4, "f32": 4, "bool": 1}
INTS = {"u8", "u16", "u32", "u64", "i8", "i16", "i32"}
INT_RANGE = {"u8": (0, 0xFF), "u16": (0, 0xFFFF), "u32": (0, 0xFFFFFFFF)}
TOP_KEYS = {"protocol", "mtu_payload", "units", "gatt", "enums", "structs", "messages", "handshake"}
FIELD_KEYS = {"name", "type", "unit", "scale", "scale_field", "count", "max_count", "variant", "doc",
              "estimate"}
CONDITIONAL_KEYS = {"when", "if", "flag", "depends_on", "condition", "only_if"}
PASCAL = re.compile(r"^[A-Z][A-Za-z0-9]*$")
SNAKE = re.compile(r"^[a-z][a-z0-9_]*$")


class SchemaError(ValueError):
    def __init__(self, errors: list[str]):
        super().__init__("\n".join(errors))
        self.errors = errors


class _V:
    def __init__(self, s: dict):
        self.s = s
        self.errors: list[str] = []
        self.units = set(s.get("units") or []) | {"none"}
        self.enums = s.get("enums") or {}
        self.structs = s.get("structs") or {}

    def err(self, msg: str) -> None:
        self.errors.append(msg)

    # --- sizes ---------------------------------------------------------------
    def type_size(self, t: str) -> int:
        if t in PRIMS:
            return PRIMS[t]
        if t in self.enums:
            return PRIMS.get(self.enums[t].get("type", "u8"), 1)
        if t in self.structs:
            return self.fields_size(self.structs[t].get("fields") or [])
        return 0

    def field_size(self, f: dict) -> int:
        if "variant" in f:
            cases = f["variant"].get("cases") or {}
            return 1 + max((self.fields_size(c.get("fields") or []) for c in cases.values()), default=0)
        elem = self.type_size(f.get("type", ""))
        if "count" in f:
            return elem * int(f["count"])
        if "max_count" in f:
            n = int(f["max_count"])
            return (1 if n <= 0xFF else 2) + elem * n
        return elem

    def fields_size(self, fields: list) -> int:
        return sum(self.field_size(f) for f in fields if isinstance(f, dict))

    # --- checks --------------------------------------------------------------
    def top(self) -> None:
        for k in set(self.s) - TOP_KEYS:
            self.err(f"unknown top-level key {k!r}")
        p = self.s.get("protocol") or {}
        if not isinstance(p.get("major"), int) or not isinstance(p.get("minor"), int):
            self.err("protocol.major and protocol.minor must be integers")
        if not isinstance(self.s.get("mtu_payload"), int):
            self.err("mtu_payload must be an integer (bytes)")
        if not self.s.get("messages"):
            self.err("no messages defined")

    def handshake(self) -> None:
        """P-8: the schema names the message and fields that carry the peer's protocol version."""
        hs = self.s.get("handshake")
        if hs is None:
            return
        msg = (self.s.get("messages") or {}).get(hs.get("message"))
        if msg is None:
            self.err(f"handshake: unknown message {hs.get('message')!r}")
            return
        top = {f.get("name"): f for f in msg.get("fields") or []}
        for key in ("major_field", "minor_field"):
            f = top.get(hs.get(key))
            if f is None or f.get("type") != "u8" or f.get("unit") != "none" or "count" in f:
                self.err(f"handshake: {key} must name a top-level u8 field with unit none")

    def gatt(self) -> set[str]:
        chars = (self.s.get("gatt") or {}).get("characteristics") or {}
        if not chars:
            self.err("gatt.characteristics must list the characteristics")
        uuids = [c.get("uuid") for c in chars.values()]
        if len(uuids) != len(set(uuids)):
            self.err("gatt: duplicate characteristic uuid")
        return set(chars)

    def enum_defs(self) -> None:
        for name, e in self.enums.items():
            if not PASCAL.match(name):
                self.err(f"enum {name}: name must be PascalCase")
            t = e.get("type", "u8")
            if t not in INT_RANGE:
                self.err(f"enum {name}: type must be u8, u16 or u32")
                continue
            values = e.get("values") or {}
            if not values:
                self.err(f"enum {name}: no values")
            nums = list(values.values())
            if len(nums) != len(set(nums)):
                self.err(f"enum {name}: duplicate value")
            lo, hi = INT_RANGE[t]
            for k, v in values.items():
                if not SNAKE.match(str(k)):
                    self.err(f"enum {name}.{k}: value name must be snake_case")
                if not isinstance(v, int) or not lo <= v <= hi:
                    self.err(f"enum {name}.{k}: value {v!r} does not fit {t}")

    def fields(self, where: str, fields: list, scope: list[dict]) -> None:
        """Check a field list. `scope` = fields of the enclosing message decoded before this list."""
        seen: set[str] = set()
        before = list(scope)
        for f in fields:
            if not isinstance(f, dict) or "name" not in f:
                self.err(f"{where}: every field needs a name")
                continue
            fw = f"{where}.{f['name']}"
            if not SNAKE.match(str(f["name"])):
                self.err(f"{fw}: field name must be snake_case")
            if f["name"] in seen:
                self.err(f"{fw}: duplicate field name")
            seen.add(f["name"])
            self.field(fw, f, before)
            before.append(f)

    def field(self, fw: str, f: dict, before: list[dict]) -> None:
        keys = set(f)
        if "offset" in keys:
            self.err(f"{fw}: explicit offsets are not allowed; fields are packed in order")
        for k in keys & CONDITIONAL_KEYS:
            self.err(f"{fw}: conditional key {k!r} is not allowed; use a typed variant (P-4)")
        for k in keys - FIELD_KEYS - CONDITIONAL_KEYS - {"offset"}:
            self.err(f"{fw}: unknown key {k!r}")
        if "count" in f and "max_count" in f:
            self.err(f"{fw}: use count or max_count, not both")
        for k in ("count", "max_count"):
            if k in f and (not isinstance(f[k], int) or f[k] < 1):
                self.err(f"{fw}: {k} must be a positive integer")

        if "variant" in f:
            if "type" in f:
                self.err(f"{fw}: a variant has cases, not a type")
            cases = f["variant"].get("cases") or {}
            if len(cases) < 2:
                self.err(f"{fw}: a variant needs at least two cases")
            tags = [c.get("tag") for c in cases.values()]
            if len(tags) != len(set(tags)) or not all(isinstance(t, int) and 0 <= t <= 255 for t in tags):
                self.err(f"{fw}: variant tags must be unique u8 values")
            for cname, c in cases.items():
                self.fields(f"{fw}[{cname}]", c.get("fields") or [], before)
            return

        t = f.get("type")
        if t in self.structs:
            for sf in self.structs[t].get("fields") or []:
                self.field(f"{fw}.{sf.get('name')}", sf, before)
            return
        if t in self.enums:
            if "unit" in f or "scale" in f:
                self.err(f"{fw}: enum fields have no unit or scale")
            return
        if t not in PRIMS:
            self.err(f"{fw}: unknown type {t!r}")
            return
        if t == "bool":
            if "unit" in f:
                self.err(f"{fw}: bool fields have no unit")
            return

        unit = f.get("unit")
        if unit is None:
            self.err(f"{fw}: missing unit (use 'none' for ids and counters)")
            return
        if unit not in self.units:
            self.err(f"{fw}: unit {unit!r} is not in the schema's units list")
        has_scale = "scale" in f or "scale_field" in f
        if "scale" in f and "scale_field" in f:
            self.err(f"{fw}: use scale or scale_field, not both")
        if unit == "none" or t == "f32":
            if has_scale:
                self.err(f"{fw}: only integer fields with a physical unit take a scale")
        elif t in INTS and not has_scale:
            self.err(f"{fw}: integer field in {unit} needs scale or scale_field (P-3)")
        if "scale" in f and not (isinstance(f["scale"], (int, float)) and f["scale"] > 0):
            self.err(f"{fw}: scale must be a positive number")
        if t == "u64" and (f.get("scale", 1) != 1 or "scale_field" in f):
            self.err(f"{fw}: u64 fields must use scale 1 (float32 cannot hold them)")
        if "scale_field" in f:
            ref = next((b for b in before if b.get("name") == f["scale_field"]), None)
            if ref is None or ref.get("type") != "f32" or "count" in ref or "max_count" in ref:
                self.err(f"{fw}: scale_field {f['scale_field']!r} must name a scalar f32 field "
                         "decoded earlier in the same message")
            elif ref.get("unit") != f"{unit}/count":
                self.err(f"{fw}: scale_field unit must be '{unit}/count'")

    def struct_defs(self) -> None:
        for name, st in self.structs.items():
            if not PASCAL.match(name):
                self.err(f"struct {name}: name must be PascalCase")
            seen = set()
            for f in st.get("fields") or []:
                n = f.get("name")
                if n in seen:
                    self.err(f"struct {name}.{n}: duplicate field name")
                seen.add(n)
                if "variant" in f or "max_count" in f:
                    self.err(f"struct {name}.{n}: structs must be fixed size")

    def messages(self, chars: set[str]) -> None:
        ids: dict[int, str] = {}
        mtu = self.s.get("mtu_payload") or 0
        for name, m in (self.s.get("messages") or {}).items():
            if not PASCAL.match(name):
                self.err(f"message {name}: name must be PascalCase")
            mid = m.get("id")
            if not isinstance(mid, int) or not 1 <= mid <= 255:
                self.err(f"message {name}: id must be 1..255")
            elif mid in ids:
                self.err(f"message {name}: duplicate id {mid:#04x} (also {ids[mid]})")
            else:
                ids[mid] = name
            if m.get("characteristic") not in chars:
                self.err(f"message {name}: characteristic {m.get('characteristic')!r} is not in gatt")
            fields = m.get("fields") or []
            self.fields(f"message {name}", fields, [])
            size = 1 + self.fields_size(fields)
            if isinstance(mtu, int) and size > mtu:
                self.err(f"message {name}: max size {size} B exceeds mtu_payload {mtu} B")


def validate(schema: dict) -> None:
    """Raise SchemaError listing every problem; return None when the schema is valid."""
    if not isinstance(schema, dict):
        raise SchemaError(["schema must be a mapping"])
    v = _V(schema)
    v.top()
    v.handshake()
    chars = v.gatt()
    v.enum_defs()
    v.struct_defs()
    v.messages(chars)
    if v.errors:
        raise SchemaError(v.errors)


def max_size(schema: dict, message: str) -> int:
    """Largest encoded size in bytes of a message, including its 1-byte id."""
    v = _V(schema)
    return 1 + v.fields_size(schema["messages"][message].get("fields") or [])
