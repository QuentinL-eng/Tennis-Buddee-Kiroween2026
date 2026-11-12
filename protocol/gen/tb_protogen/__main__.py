"""`python -m tb_protogen generate|check` (requirements P-2, P-5).

generate: write C, Python, Swift and TS bindings to protocol/generated/.
check:    regenerate in memory and fail if any file under protocol/generated/ differs, is missing or is extra.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from . import gen_c, gen_py, gen_swift, gen_ts
from .load import load_file
from .model import build
from .validate import SchemaError

PROTOCOL = Path(__file__).resolve().parents[2]
SCHEMA = PROTOCOL / "racket.proto.yaml"
OUT = PROTOCOL / "generated"
EMITTERS = {"c": gen_c.emit, "python": gen_py.emit, "swift": gen_swift.emit, "ts": gen_ts.emit}


def render(schema_path: Path) -> dict[str, str]:
    """Return {path relative to protocol/generated: text} for every language."""
    raw, sha = load_file(schema_path)
    model = build(raw, sha)
    files = {}
    for lang, emit in EMITTERS.items():
        for rel, text in emit(model).items():
            files[f"{lang}/{rel}"] = text if text.endswith("\n") else text + "\n"
    return files


def write(files: dict[str, str], out: Path) -> None:
    for rel, text in files.items():
        p = out / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
    for p in out.rglob("*"):
        if p.is_file() and p.relative_to(out).as_posix() not in files and "__pycache__" not in p.parts:
            p.unlink()  # stale output from a removed message or language


def check(files: dict[str, str], out: Path) -> list[str]:
    problems = []
    for rel, text in sorted(files.items()):
        p = out / rel
        if not p.is_file():
            problems.append(f"missing: protocol/generated/{rel}")
        elif p.read_text() != text:
            problems.append(f"stale: protocol/generated/{rel}")
    if out.is_dir():
        for p in sorted(out.rglob("*")):
            rel = p.relative_to(out).as_posix()
            if p.is_file() and rel not in files and "__pycache__" not in p.parts:
                problems.append(f"extra: protocol/generated/{rel}")
    return problems


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(prog="tb_protogen")
    ap.add_argument("command", choices=["generate", "check"])
    ap.add_argument("--schema", type=Path, default=SCHEMA)
    ap.add_argument("--out", type=Path, default=OUT)
    args = ap.parse_args(argv)
    try:
        files = render(args.schema)
    except SchemaError as e:
        print("schema invalid:", *e.errors, sep="\n  ", file=sys.stderr)
        return 1
    if args.command == "generate":
        write(files, args.out)
        print(f"generated {len(files)} files in {args.out}")
        return 0
    problems = check(files, args.out)
    for p in problems:
        print(p, file=sys.stderr)
    if problems:
        print("run `make protocol` and commit protocol/generated/ with the schema", file=sys.stderr)
        return 1
    print(f"protocol bindings up to date ({len(files)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
