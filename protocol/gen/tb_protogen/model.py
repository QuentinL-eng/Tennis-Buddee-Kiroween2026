"""Typed model of a validated schema, shared by every language emitter."""

from __future__ import annotations

import re
from dataclasses import dataclass, field

from .validate import INTS, PRIMS, max_size, validate


def snake(name: str) -> str:
    return re.sub(r"(?<=[a-z0-9])([A-Z])", r"_\1", name).lower()


def pascal(name: str) -> str:
    return "".join(p[:1].upper() + p[1:] for p in name.split("_"))


def camel(name: str) -> str:
    p = pascal(name)
    return p[:1].lower() + p[1:]


@dataclass
class Case:
    name: str
    tag: int
    fields: list["Field"]


@dataclass
class Field:
    name: str
    kind: str                    # "prim" | "enum" | "struct" | "variant"
    type: str = ""               # prim name, enum name or struct name
    unit: str | None = None
    scale: float | None = None
    scale_field: str | None = None
    count: int | None = None     # fixed array length
    max_count: int | None = None  # variable array, length-prefixed
    cases: list[Case] = field(default_factory=list)
    doc: str = ""
    estimate: bool = False

    @property
    def is_array(self) -> bool:
        return self.count is not None or self.max_count is not None

    @property
    def prefix_type(self) -> str:
        return "u8" if (self.max_count or 0) <= 0xFF else "u16"

    @property
    def is_scaled(self) -> bool:
        """True when the wire integer is converted to an SI float. `scale: 1` keeps an exact integer."""
        return self.kind == "prim" and self.type in INTS and (
            (self.scale is not None and self.scale != 1.0) or bool(self.scale_field))

    @property
    def is_physical(self) -> bool:
        return self.unit not in (None, "none")


@dataclass
class Enum:
    name: str
    type: str
    values: list[tuple[str, int]]


@dataclass
class Struct:
    name: str
    fields: list[Field]


@dataclass
class Message:
    name: str
    id: int
    characteristic: str
    fields: list[Field]
    max_size: int  # bytes, including the 1-byte message id
    doc: str = ""


@dataclass
class Schema:
    major: int
    minor: int
    mtu_payload: int
    sha256: str
    characteristics: dict[str, dict]
    enums: list[Enum]
    structs: list[Struct]
    messages: list[Message]
    service_uuid: str = ""
    handshake: dict | None = None  # {"message", "major_field", "minor_field"} (P-8)

    def enum(self, name: str) -> Enum:
        return next(e for e in self.enums if e.name == name)

    def struct(self, name: str) -> Struct:
        return next(s for s in self.structs if s.name == name)


def _field(raw: dict, enums: dict, structs: dict) -> Field:
    f = Field(name=raw["name"], kind="prim", doc=raw.get("doc", ""), estimate=bool(raw.get("estimate")))
    if "variant" in raw:
        f.kind = "variant"
        f.cases = [Case(n, c["tag"], [_field(x, enums, structs) for x in c.get("fields") or []])
                   for n, c in raw["variant"]["cases"].items()]
        f.cases.sort(key=lambda c: c.tag)
        return f
    f.type = raw["type"]
    f.kind = "enum" if f.type in enums else "struct" if f.type in structs else "prim"
    assert f.kind != "prim" or f.type in PRIMS
    f.unit = raw.get("unit")
    f.scale = float(raw["scale"]) if "scale" in raw else None
    f.scale_field = raw.get("scale_field")
    f.count = raw.get("count")
    f.max_count = raw.get("max_count")
    return f


def build(raw: dict, sha256: str) -> Schema:
    """Validate `raw` and return the typed model. Raises SchemaError when invalid."""
    validate(raw)
    enums_raw = raw.get("enums") or {}
    structs_raw = raw.get("structs") or {}
    gatt = raw.get("gatt") or {}
    return Schema(
        major=raw["protocol"]["major"],
        minor=raw["protocol"]["minor"],
        mtu_payload=raw["mtu_payload"],
        sha256=sha256,
        service_uuid=gatt.get("service_uuid", ""),
        handshake=raw.get("handshake"),
        characteristics=gatt.get("characteristics") or {},
        enums=[Enum(n, e.get("type", "u8"), sorted(e["values"].items(), key=lambda kv: kv[1]))
               for n, e in enums_raw.items()],
        structs=[Struct(n, [_field(x, enums_raw, structs_raw) for x in s["fields"]])
                 for n, s in structs_raw.items()],
        messages=sorted(
            (Message(n, m["id"], m["characteristic"], [_field(x, enums_raw, structs_raw) for x in m["fields"]],
                     max_size(raw, n), m.get("doc", ""))
             for n, m in raw["messages"].items()),
            key=lambda m: m.id),
    )
