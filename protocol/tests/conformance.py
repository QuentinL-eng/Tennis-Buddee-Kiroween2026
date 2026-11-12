"""Turn vectors.json into C, Swift and TS test programs (requirement P-10).

Each program decodes every vector's bytes, compares every field with the expected value exactly (floats are
float32, compared bit-for-bit), and re-encodes to the same bytes. Test code only; nothing here ships.
"""

from __future__ import annotations

import json
import struct

from tb_protogen.load import load_file
from tb_protogen.model import Field, Schema, build, camel, pascal, snake

from make_vectors import SCHEMA, VECTORS

SWIFT_INT = {"u8": "UInt8", "u16": "UInt16", "u32": "UInt32", "u64": "UInt64", "i8": "Int8", "i16": "Int16",
             "i32": "Int32"}


def load() -> tuple[Schema, list[dict]]:
    raw, sha = load_file(SCHEMA)
    return build(raw, sha), json.loads(VECTORS.read_text())["vectors"]


def f32_bits(x: float) -> int:
    return struct.unpack("<I", struct.pack("<f", x))[0]


def c_float(x: float) -> str:
    return f"{float(x).hex()}f"  # exact hex float literal


# --------------------------------------------------------------------------- C
class _C:
    def __init__(self, s: Schema):
        self.s = s

    def checks(self, fields: list[Field], val: dict, path: str, owner: str, scope: dict[str, str]) -> list[str]:
        out, scope = [], dict(scope)
        for f in fields:
            p = f"{path}{f.name}"
            scope[f.name] = p
            v = val[f.name]
            if f.kind == "variant":
                case = next(c for c in f.cases if c.name == v["case"])
                out.append(f"CHECK({p}.tag == TB_{owner.upper()}_{f.name.upper()}_{case.name.upper()});")
                out += self.checks(case.fields, v, f"{p}.as.{case.name}.", f"{owner}_{f.name}_{case.name}", scope)
                continue
            if f.max_count:
                out.append(f"CHECK({p}_count == {len(v)});")
            items = list(enumerate(v)) if f.is_array else [(None, v)]
            for i, x in items:
                out += self.one(f, x, p, i, owner, scope)
        return out

    def one(self, f: Field, x, p: str, i: int | None, owner: str, scope: dict[str, str]) -> list[str]:
        e = f"{p}[{i}]" if i is not None else p
        if f.kind == "struct":
            out = []
            sname = snake(f.type)
            for sf in self.s.struct(f.type).fields:
                sx = x[sf.name]
                if sf.is_scaled:
                    arg = f", {scope[sf.scale_field]}" if sf.scale_field else ""
                    out.append(f"CHECK(tb_{sname}_{sf.name}_si(&{e}{arg}) == {c_float(sx)});")
                else:
                    out += self.one(sf, sx, f"{e}.{sf.name}", None, sname, scope)
            return out
        if f.kind == "enum":
            return [f"CHECK({e} == TB_{snake(f.type).upper()}_{x.upper()});"]
        if f.type == "bool":
            return [f"CHECK({e} == {'true' if x else 'false'});"]
        if f.type == "f32":
            return [f"CHECK({e} == {c_float(x)});"]
        if f.is_scaled:
            acc = f"tb_{owner}_{f.name}_si(&m" + (f", {i}" if i is not None else "") + ")"
            return [f"CHECK({acc} == {c_float(x)});"]
        lit = f"UINT64_C({x})" if f.type == "u64" else (f"{x}" if x >= 0 else f"({x})")
        if f.type == "i32" and x == -2**31:
            lit = "INT32_MIN"
        return [f"CHECK({e} == {lit});"]

    def program(self, vectors: list[dict]) -> str:
        msgs = {m.name: m for m in self.s.messages}
        out = ['#include "tb_proto/tb_proto.h"', "#include <stdio.h>", "#include <string.h>", "",
               '#define CHECK(c) do { if (!(c)) { printf("FAIL %s line %d: %s\\n", NAME, __LINE__, #c); '
               "return 1; } } while (0)", ""]
        for k, v in enumerate(vectors):
            n = snake(v["message"])
            b = bytes.fromhex(v["hex"])
            out += [f"static int vec{k}(void)", "{", f'    static const char NAME[] = "{v["name"]}";',
                    f"    static const uint8_t bytes[] = {{ {', '.join(str(x) for x in b)} }};",
                    f"    tb_{n}_t m;", "    uint8_t out[512];", "    size_t len = 0;",
                    f"    CHECK(tb_{n}_decode(&m, bytes, sizeof bytes) == TB_OK);",
                    *["    " + c for c in self.checks(msgs[v["message"]].fields, v["value"], "m.", n, {})],
                    f"    CHECK(tb_{n}_encode(&m, out, sizeof out, &len) == TB_OK);",
                    "    CHECK(len == sizeof bytes && memcmp(out, bytes, len) == 0);", "    return 0;", "}", ""]
        calls = " || ".join(f"vec{k}()" for k in range(len(vectors)))
        out += ["int main(void)", "{", f"    if ({calls}) return 1;",
                f'    printf("c vectors ok (%d)\\n", {len(vectors)});', "    return 0;", "}", ""]
        return "\n".join(out)


# --------------------------------------------------------------------------- Swift
class _Sw:
    def __init__(self, s: Schema):
        self.s = s

    def value(self, f: Field, x, owner: str) -> str:
        if f.is_array:
            el = Field(**{**f.__dict__, "count": None, "max_count": None})
            return "[" + ", ".join(self.value(el, y, owner) for y in x) + "]"
        if f.kind == "variant":
            case = next(c for c in f.cases if c.name == x["case"])
            if not case.fields:
                return f".{camel(case.name)}"
            cname = f"{owner}{pascal(f.name)}{pascal(case.name)}"
            return f".{camel(case.name)}({cname}({self.args(case.fields, x, cname)}))"
        if f.kind == "struct":
            return f"{f.type}({self.args(self.s.struct(f.type).fields, x, f.type)})"
        if f.kind == "enum":
            return f".{camel(x)}"
        if f.type == "bool":
            return "true" if x else "false"
        if f.type == "f32" or f.is_scaled:
            return f"Float(bitPattern: 0x{f32_bits(x):08x})"
        return f"{SWIFT_INT[f.type]}({x})"

    def args(self, fields: list[Field], val: dict, owner: str) -> str:
        return ", ".join(f"{camel(f.name)}: {self.value(f, val[f.name], owner)}" for f in fields)

    def program(self, vectors: list[dict]) -> str:
        msgs = {m.name: m for m in self.s.messages}
        out = ["import Foundation", "",
               "func check(_ ok: Bool, _ what: String) { if !ok { print(\"FAIL \\(what)\"); exit(1) } }", ""]
        for k, v in enumerate(vectors):
            m = v["message"]
            b = ", ".join(str(x) for x in bytes.fromhex(v["hex"]))
            out += [f"func vec{k}() throws {{", f"    let bytes: [UInt8] = [{b}]",
                    f"    let expected: {m} = {m}({self.args(msgs[m].fields, v['value'], m)})",
                    f"    check(try {m}.decode(bytes) == expected, \"{v['name']} decode\")",
                    f"    check(try expected.encode() == bytes, \"{v['name']} encode\")", "}", ""]
        out += [*[f"try! vec{k}()" for k in range(len(vectors))], f'print("swift vectors ok ({len(vectors)})")', ""]
        return "\n".join(out)


# --------------------------------------------------------------------------- TypeScript
class _Ts:
    def __init__(self, s: Schema):
        self.s = s

    def value(self, f: Field, x) -> str:
        if f.is_array:
            el = Field(**{**f.__dict__, "count": None, "max_count": None})
            return "[" + ", ".join(self.value(el, y) for y in x) + "]"
        if f.kind == "variant":
            case = next(c for c in f.cases if c.name == x["case"])
            body = self.obj(case.fields, x)
            return f'{{ kind: "{camel(case.name)}"' + (f", {body[2:-2]} }}" if case.fields else " }")
        if f.kind == "struct":
            return self.obj(self.s.struct(f.type).fields, x)
        if f.kind == "enum":
            return str(dict(self.s.enum(f.type).values)[x])
        if f.type == "bool":
            return "true" if x else "false"
        if f.type == "u64":
            return f"{x}n"
        return repr(float(x)) if (f.type == "f32" or f.is_scaled) else str(x)

    def obj(self, fields: list[Field], val: dict) -> str:
        return "{ " + ", ".join(f"{camel(f.name)}: {self.value(f, val[f.name])}" for f in fields) + " }"

    def program(self, vectors: list[dict]) -> str:
        msgs = {m.name: m for m in self.s.messages}
        names = sorted({v["message"] for v in vectors})
        out = ['import assert from "node:assert/strict";', 'import { test } from "node:test";',
               f'import {{ {", ".join(names)} }} from "./tb_proto.ts";', ""]
        for v in vectors:
            m = v["message"]
            b = ", ".join(str(x) for x in bytes.fromhex(v["hex"]))
            out += [f'test("{v["name"]}", () => {{', f"  const bytes = Uint8Array.from([{b}]);",
                    f"  const expected: {m} = {self.obj(msgs[m].fields, v['value'])};",
                    f"  assert.deepEqual({m}.decode(bytes), expected);",
                    f"  assert.deepEqual({m}.encode(expected), bytes);", "});", ""]
        return "\n".join(out)


def c_program() -> str:
    s, v = load()
    return _C(s).program(v)


def swift_program() -> str:
    s, v = load()
    return _Sw(s).program(v)


def ts_program() -> str:
    s, v = load()
    return _Ts(s).program(v)
