"""Parse core/include/rk/config.h and write its Python and Swift views (requirement C-2).

`python core/tools/gen_config.py`          write the views
`python core/tools/gen_config.py --check`  fail if a view is stale
"""

from __future__ import annotations

import ast
import hashlib
import operator
import re
import struct
import sys
from dataclasses import dataclass
from pathlib import Path

CORE = Path(__file__).resolve().parents[1]
CONFIG_H = CORE / "include" / "rk" / "config.h"
PY_OUT = CORE / "bindings" / "python" / "tb_core" / "config.py"
SWIFT_OUT = CORE / "bindings" / "swift" / "TBCore" / "CoreConfig.swift"
C_EXPECT_OUT = CORE / "tests" / "config_expect.h"  # test-only: generator's values for the C parity test

PROVENANCE = ("measured", "fitted", "assumed", "datasheet", "derived", "defined")
LINE = re.compile(r"^#define (RK_[A-Z0-9_]+) (.+?) /\* ([^|*]+)\|([^|*]+)\|([^*]*)\*/\s*$")
DEFINE = re.compile(r"^#define (RK_[A-Z0-9_]+)\b")
NUM = re.compile(r"(?<![A-Za-z0-9_])(\d+\.\d*|\d*\.\d+|\d+)(?:[eE][-+]?\d+)?[fFuU]?")
OPS = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul, ast.Div: operator.truediv}


@dataclass
class Const:
    name: str
    value: int | float | list
    unit: str
    provenance: str
    source: str
    expr: str


class ConfigError(ValueError):
    pass


def _f32(x: float) -> float:
    return struct.unpack("<f", struct.pack("<f", x))[0]


def _eval(expr: str, env: dict) -> int | float:
    """Evaluate like C: float literals are float32 and every float operation rounds to float32."""
    def ev(n: ast.AST):
        if isinstance(n, ast.Constant) and isinstance(n.value, (int, float)):
            return _f32(n.value) if isinstance(n.value, float) else n.value
        if isinstance(n, ast.Name) and n.id in env and not isinstance(env[n.id], list):
            return env[n.id]
        if isinstance(n, ast.BinOp) and type(n.op) in OPS:
            a, b = ev(n.left), ev(n.right)
            if isinstance(a, int) and isinstance(b, int) and not isinstance(n.op, ast.Div):
                return OPS[type(n.op)](a, b)
            return _f32(OPS[type(n.op)](_f32(a), _f32(b)))
        if isinstance(n, ast.UnaryOp) and isinstance(n.op, ast.USub):
            return -ev(n.operand)
        raise ConfigError(f"unsupported expression: {expr}")
    # "1.5f" -> float literal; a plain "2" stays int; "2.0" without f would be a C double, so refuse it.
    for m in NUM.finditer(expr):
        lit = m.group(0)
        if ("." in lit or "e" in lit.lower()) and not lit.lower().endswith("f"):
            raise ConfigError(f"float literal {lit} needs an f suffix (C would make it a double): {expr}")
    py = NUM.sub(lambda m: m.group(0).rstrip("fFuU") + (".0" if m.group(0)[-1] in "fF" and "." not in
                                                         m.group(0) and "e" not in m.group(0).lower() else ""), expr)
    return ev(ast.parse(py, mode="eval").body)


def parse(text: str) -> list[Const]:
    consts: list[Const] = []
    env: dict = {}
    guard = None
    for n, line in enumerate(text.splitlines(), 1):
        if not DEFINE.match(line):
            continue
        name = DEFINE.match(line).group(1)
        if guard is None and line.strip() == f"#define {name}":
            guard = name  # include guard
            continue
        m = LINE.match(line)
        if not m:
            raise ConfigError(f"config.h:{n}: {name} needs a trailing comment 'unit | provenance | source'")
        _, expr, unit, prov, source = (g.strip() for g in m.groups())
        if not unit:
            raise ConfigError(f"config.h:{n}: {name} has no unit")
        if prov not in PROVENANCE:
            raise ConfigError(f"config.h:{n}: {name} provenance {prov!r} is not one of {PROVENANCE}")
        if prov != "derived" and not source:
            raise ConfigError(f"config.h:{n}: {name} needs a source")
        if name in env:
            raise ConfigError(f"config.h:{n}: {name} defined twice")
        if expr.startswith("{"):
            value: int | float | list = [_eval(x.strip(), env) for x in expr.strip("{} ").split(",")]
        else:
            value = _eval(expr, env)
        if prov == "derived" and not re.search(r"RK_[A-Z]", expr):
            raise ConfigError(f"config.h:{n}: {name} is 'derived' but uses no other constant")
        env[name] = value
        consts.append(Const(name, value, unit, prov, source, expr))
    return consts


def _py_value(v) -> str:
    return "(" + ", ".join(_py_value(x) for x in v) + ",)" if isinstance(v, list) else repr(v)


def _swift_value(v) -> str:
    if isinstance(v, list):
        return "[" + ", ".join(_swift_value(float(x)) for x in v) + "]"
    return repr(v)


def _swift_type(v) -> str:
    if isinstance(v, list):
        return "[Float]"
    return "Int" if isinstance(v, int) else "Float"


def render(text: str) -> dict[Path, str]:
    consts = parse(text)
    sha = hashlib.sha256(text.encode()).hexdigest()
    py = [f'"""GENERATED, DO NOT EDIT. Source: core/include/rk/config.h (sha256 {sha}).',
          'Regenerate with `make core-config`."""', "", "from typing import NamedTuple", "", "",
          "class Provenance(NamedTuple):", "    unit: str", "    provenance: str", "    source: str", ""]
    for c in consts:
        py.append(f"{c.name.removeprefix('RK_')} = {_py_value(c.value)}  # {c.unit}, {c.provenance}")
    py += ["", "PROVENANCE = {"]
    py += [f"    {c.name.removeprefix('RK_')!r}: Provenance({c.unit!r}, {c.provenance!r}, {c.source!r})," for c in consts]
    py += ["}", ""]
    sw = [f"// GENERATED, DO NOT EDIT. Source: core/include/rk/config.h (sha256 {sha}).",
          "// Regenerate with `make core-config`.", "", "public enum CoreConfig {"]
    for c in consts:
        ident = "".join(p.capitalize() for p in c.name.removeprefix("RK_").lower().split("_"))
        ident = ident[0].lower() + ident[1:]
        src = f" {c.source}" if c.source else ""
        sw += [f"    /// {c.unit}, {c.provenance}.{src}",
               f"    public static let {ident}: {_swift_type(c.value)} = {_swift_value(c.value)}"]
    sw += ["}", ""]
    ce = [f"/* GENERATED, DO NOT EDIT. Test-only expected values from core/tools/gen_config.py (sha256 {sha}).",
          " * test_config.c compares them bit-for-bit with what C computes from config.h. */",
          "#ifndef RK_CONFIG_EXPECT_H", "#define RK_CONFIG_EXPECT_H"]
    ce += [f"#define EXPECT_{c.name.removeprefix('RK_')} {float(c.value).hex()}f" for c in consts
           if isinstance(c.value, float)]
    ce += ["#endif", ""]
    return {PY_OUT: "\n".join(py), SWIFT_OUT: "\n".join(sw), C_EXPECT_OUT: "\n".join(ce)}


def main(argv: list[str]) -> int:
    try:
        files = render(CONFIG_H.read_text())
    except ConfigError as e:
        print(e, file=sys.stderr)
        return 1
    if "--check" in argv:
        stale = [p for p, t in files.items() if not p.exists() or p.read_text() != t]
        for p in stale:
            print(f"stale: {p.relative_to(CORE.parent)} (run `make core-config`)", file=sys.stderr)
        if not stale:
            print(f"core config views up to date ({len(files)} files)")
        return 1 if stale else 0
    for p, t in files.items():
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(t)
    print(f"wrote {len(files)} config views")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
