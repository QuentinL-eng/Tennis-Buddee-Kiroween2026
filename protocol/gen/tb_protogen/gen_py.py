"""Python emitter (requirement P-2). Decoded objects hold SI floats for scaled fields.

Float maths reproduces the C code exactly: every step is rounded to float32 (_f32) and quantisation rounds
half away from zero, so Python and C encode the same value to the same counts and decode to the same float.
"""

from __future__ import annotations

from .gen_c import ERRORS
from .model import Field, Message, Schema, Struct, pascal

FMT = {"u8": "B", "u16": "H", "u32": "I", "u64": "Q", "i8": "b", "i16": "h", "i32": "i", "f32": "f"}
LIMITS = {"u8": (0, 255), "u16": (0, 65535), "u32": (0, 4294967295),
          "i8": (-128, 127), "i16": (-32768, 32767), "i32": (-2147483648, 2147483647)}

RUNTIME = '''
class ProtoError(ValueError):
    """Raised on any encode/decode failure. `code` matches the C tb_err_t name without TB_."""

    def __init__(self, code: str, detail: str = ""):
        super().__init__(f"{code}: {detail}" if detail else code)
        self.code = code


ERROR_CODES = {ERRORS}


def _f32(x: float) -> float:
    return _struct.unpack("<f", _struct.pack("<f", x))[0]


def _si(raw: int, scale: float) -> float:
    return _f32(_f32(float(raw)) * _f32(scale))


def _q(value: float, scale: float, lo: int, hi: int) -> int:
    q = _f32(_f32(value) / _f32(scale))
    if q != q:
        raise ProtoError("ERR_RANGE", "NaN")
    q = _f32(q + 0.5) if q >= 0.0 else _f32(q - 0.5)
    if q <= lo - 1.0 or q >= hi + 1.0:
        raise ProtoError("ERR_RANGE", f"{value} at scale {scale}")
    return int(q)


class _W:
    def __init__(self) -> None:
        self.parts: list[bytes] = []

    def put(self, fmt: str, v) -> None:
        try:
            self.parts.append(_struct.pack("<" + fmt, v))
        except _struct.error as e:
            raise ProtoError("ERR_RANGE", str(e)) from None

    def done(self) -> bytes:
        return b"".join(self.parts)


class _R:
    def __init__(self, buf: bytes) -> None:
        self.buf = bytes(buf)
        self.n = 0

    def get(self, fmt: str):
        size = _struct.calcsize("<" + fmt)
        if len(self.buf) - self.n < size:
            raise ProtoError("ERR_SHORT")
        (v,) = _struct.unpack_from("<" + fmt, self.buf, self.n)
        self.n += size
        return v

    def boolean(self) -> bool:
        v = self.get("B")
        if v > 1:
            raise ProtoError("ERR_BOOL")
        return v == 1

    def end(self) -> None:
        if self.n != len(self.buf):
            raise ProtoError("ERR_LONG")


def _enum(cls, v):
    try:
        return cls(v)
    except ValueError:
        raise ProtoError("ERR_ENUM", f"{cls.__name__}={v!r}") from None
'''


class _Py:
    def __init__(self, s: Schema):
        self.s = s
        self.out: list[str] = []

    def ptype(self, f: Field, owner: str) -> str:
        if f.kind == "variant":
            t = " | ".join(f"{owner}{pascal(f.name)}{pascal(c.name)}" for c in f.cases)
        elif f.kind in ("enum", "struct"):
            t = f.type
        elif f.type == "bool":
            t = "bool"
        elif f.type == "f32" or f.is_scaled:
            t = "float"
        else:
            t = "int"
        return f"list[{t}]" if f.is_array else t

    def default(self, f: Field, owner: str) -> str:
        if f.is_array:
            return "_field(default_factory=list)"
        if f.kind == "variant":
            return f"_field(default_factory={owner}{pascal(f.name)}{pascal(f.cases[0].name)})"
        if f.kind == "struct":
            return f"_field(default_factory={f.type})"
        if f.kind == "enum":
            return f"{f.type}({self.s.enum(f.type).values[0][1]})"
        return {"bool": "False"}.get(f.type, "0.0" if self.ptype(f, owner) == "float" else "0")

    def dataclass(self, name: str, fields: list[Field], owner: str, extra: list[str]) -> None:
        for f in fields:
            if f.kind == "variant":
                for c in f.cases:
                    cname = f"{owner}{pascal(f.name)}{pascal(c.name)}"
                    self.dataclass(cname, c.fields, cname, [f"    TAG: _ClassVar[int] = {c.tag}",
                                                            f'    CASE: _ClassVar[str] = "{c.name}"'])
        self.out += ["", "", "@_dataclass", f"class {name}:", *extra]
        for f in fields:
            note = f"  # {f.unit}{', estimate' if f.estimate else ''}" if f.is_physical else ""
            self.out.append(f"    {f.name}: {self.ptype(f, owner)} = {self.default(f, owner)}{note}")
        if not fields and not extra:
            self.out.append("    pass")

    # --- encode -------------------------------------------------------------
    def enc_one(self, f: Field, e: str, scope: dict[str, str], ind: str) -> list[str]:
        if f.kind == "struct":
            return [f"{ind}_enc_{f.type}(w, {e}, {self.scale_args(f.type, scope)})"]
        if f.kind == "enum":
            return [f"{ind}w.put('{FMT[self.s.enum(f.type).type]}', int(_enum({f.type}, {e})))"]
        if f.type == "bool":
            return [f"{ind}w.put('B', 1 if {e} else 0)"]
        if f.is_scaled:
            sc = repr(f.scale) if f.scale is not None else scope[f.scale_field]
            lo, hi = LIMITS[f.type]
            return [f"{ind}w.put('{FMT[f.type]}', _q({e}, {sc}, {lo}, {hi}))"]
        if f.type == "f32":
            return [f"{ind}w.put('f', _f32({e}))"]
        return [f"{ind}w.put('{FMT[f.type]}', {e})"]

    def enc_fields(self, fields: list[Field], obj: str, owner: str, scope: dict[str, str], ind: str) -> list[str]:
        out, scope = [], dict(scope)
        for f in fields:
            e = f"{obj}.{f.name}"
            scope[f.name] = e
            if f.kind == "variant":
                for i, c in enumerate(f.cases):
                    cls = f"{owner}{pascal(f.name)}{pascal(c.name)}"
                    out.append(f"{ind}{'if' if i == 0 else 'elif'} isinstance({e}, {cls}):")
                    out.append(f"{ind}    w.put('B', {c.tag})")
                    out += self.enc_fields(c.fields, e, cls, scope, ind + "    ")
                out += [f"{ind}else:", f"{ind}    raise ProtoError('ERR_TAG', type({e}).__name__)"]
                continue
            if f.is_array:
                limit = f.max_count or f.count
                cmp = ">" if f.max_count else "!="
                out.append(f"{ind}if len({e}) {cmp} {limit}:")
                out.append(f"{ind}    raise ProtoError('ERR_COUNT', '{f.name}')")
                if f.max_count:
                    out.append(f"{ind}w.put('{FMT[f.prefix_type]}', len({e}))")
                out.append(f"{ind}for x in {e}:")
                out += self.enc_one(f, "x", scope, ind + "    ")
            else:
                out += self.enc_one(f, e, scope, ind)
        return out

    # --- decode -------------------------------------------------------------
    def dec_one(self, f: Field, scope: dict[str, str]) -> str:
        if f.kind == "struct":
            return f"_dec_{f.type}(r, {self.scale_args(f.type, scope)})"
        if f.kind == "enum":
            return f"_enum({f.type}, r.get('{FMT[self.s.enum(f.type).type]}'))"
        if f.type == "bool":
            return "r.boolean()"
        if f.is_scaled:
            sc = repr(f.scale) if f.scale is not None else scope[f.scale_field]
            return f"_si(r.get('{FMT[f.type]}'), {sc})"
        return f"r.get('{FMT[f.type]}')"

    def dec_fields(self, fields: list[Field], d: str, owner: str, scope: dict[str, str], ind: str) -> list[str]:
        out, scope = [f"{ind}{d} = {{}}"], dict(scope)
        for f in fields:
            scope[f.name] = f"{d}['{f.name}']"
            if f.kind == "variant":
                out.append(f"{ind}tag = r.get('B')")
                for i, c in enumerate(f.cases):
                    cls = f"{owner}{pascal(f.name)}{pascal(c.name)}"
                    out.append(f"{ind}{'if' if i == 0 else 'elif'} tag == {c.tag}:")
                    out += self.dec_fields(c.fields, f"{d}_{c.name}", cls, scope, ind + "    ")
                    out.append(f"{ind}    {d}['{f.name}'] = {cls}(**{d}_{c.name})")
                out += [f"{ind}else:", f"{ind}    raise ProtoError('ERR_TAG', str(tag))"]
            elif f.is_array:
                if f.max_count:
                    out.append(f"{ind}n = r.get('{FMT[f.prefix_type]}')")
                    out.append(f"{ind}if n > {f.max_count}:")
                    out.append(f"{ind}    raise ProtoError('ERR_COUNT', '{f.name}')")
                else:
                    out.append(f"{ind}n = {f.count}")
                out.append(f"{ind}{d}['{f.name}'] = [{self.dec_one(f, scope)} for _ in range(n)]")
            else:
                out.append(f"{ind}{d}['{f.name}'] = {self.dec_one(f, scope)}")
        return out

    # --- scale plumbing for structs -------------------------------------------
    def needed_scales(self, struct_name: str) -> list[str]:
        names: list[str] = []
        for f in self.s.struct(struct_name).fields:
            if f.scale_field and f.scale_field not in names:
                names.append(f.scale_field)
            if f.kind == "struct":
                names += [n for n in self.needed_scales(f.type) if n not in names]
        return names

    def scale_args(self, struct_name: str, scope: dict[str, str]) -> str:
        return "{" + ", ".join(f"'{n}': {scope[n]}" for n in self.needed_scales(struct_name)) + "}"

    def struct(self, st: Struct) -> None:
        self.dataclass(st.name, st.fields, st.name, [])
        scope = {n: f"sc['{n}']" for n in self.needed_scales(st.name)}
        self.out += ["", "", f"def _enc_{st.name}(w: _W, v: {st.name}, sc: dict) -> None:",
                     *self.enc_fields(st.fields, "v", st.name, scope, "    "),
                     "", "", f"def _dec_{st.name}(r: _R, sc: dict) -> {st.name}:",
                     *self.dec_fields(st.fields, "d", st.name, scope, "    "),
                     f"    return {st.name}(**d)"]

    def message(self, m: Message) -> None:
        extra = [f'    """{m.doc.strip() or m.name} (characteristic {m.characteristic!r})."""',
                 f"    ID: _ClassVar[int] = 0x{m.id:02x}", f"    MAX_SIZE: _ClassVar[int] = {m.max_size}"]
        self.dataclass(m.name, m.fields, m.name, extra)
        self.out += ["", "    def encode(self) -> bytes:", "        w = _W()", "        w.put('B', self.ID)",
                     *self.enc_fields(m.fields, "self", m.name, {}, "        "), "        return w.done()",
                     "", "    @classmethod", f"    def decode(cls, buf: bytes) -> \"{m.name}\":",
                     "        r = _R(buf)", "        if r.get('B') != cls.ID:", "            raise ProtoError('ERR_ID')",
                     *self.dec_fields(m.fields, "d", m.name, {}, "        "), "        r.end()",
                     "        return cls(**d)"]


def emit(s: Schema) -> dict[str, str]:
    g = _Py(s)
    errors = "{" + ", ".join(f"{n!r}: {v}" for n, v, _ in ERRORS) + "}"
    g.out += [f'"""GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml', f"schema sha256 {s.sha256}",
              'Regenerate with `make protocol`."""', "", "from __future__ import annotations", "",
              "import struct as _struct", "from dataclasses import dataclass as _dataclass, field as _field",
              "from enum import IntEnum as _IntEnum", "from typing import ClassVar as _ClassVar", "",
              f"MAJOR = {s.major}", f"MINOR = {s.minor}", f'SCHEMA_SHA256 = "{s.sha256}"',
              f"MTU_PAYLOAD = {s.mtu_payload}", RUNTIME.replace("{ERRORS}", errors).rstrip()]
    for e in s.enums:
        g.out += ["", "", f"class {e.name}(_IntEnum):", *[f"    {k.upper()} = {v}" for k, v in e.values]]
    for st in s.structs:
        g.struct(st)
    for m in s.messages:
        g.message(m)
    if s.handshake:
        hs = s.handshake
        g.out += ["", "", f"def check_compatible(peer: {hs['message']}) -> None:",
                  '    """P-8: raise ProtoError(ERR_VERSION) unless the peer reports our protocol major."""',
                  f"    if peer.{hs['major_field']} != MAJOR:",
                  f"        raise ProtoError('ERR_VERSION', f\"peer {{peer.{hs['major_field']}}}."
                  f"{{peer.{hs['minor_field']}}}, we speak {{MAJOR}}.{{MINOR}}\")"]
    if s.service_uuid:
        chars = ", ".join(f"{n!r}: ({c['uuid']!r}, {tuple(c['properties'])!r})" for n, c in s.characteristics.items())
        g.out += ["", "", "# GATT layout (racket = peripheral): name -> (uuid, properties)",
                  f"GATT_SERVICE_UUID = {s.service_uuid!r}", f"GATT_CHARACTERISTICS = {{{chars}}}",
                  "MESSAGE_CHARACTERISTIC = {" + ", ".join(f"{m.name}.ID: {m.characteristic!r}" for m in s.messages)
                  + "}"]
    g.out += ["", "", "MESSAGES = {" + ", ".join(f"{m.name}.ID: {m.name}" for m in s.messages) + "}", "", "",
              "def decode_any(buf: bytes):", '    """Decode any message by its id byte."""',
              "    if not buf:", "        raise ProtoError('ERR_SHORT')",
              "    cls = MESSAGES.get(buf[0])", "    if cls is None:", "        raise ProtoError('ERR_ID', str(buf[0]))",
              "    return cls.decode(buf)", ""]
    return {"tb_proto/__init__.py": "\n".join(g.out)}
