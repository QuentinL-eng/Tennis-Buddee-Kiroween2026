"""Compare installed tool versions with docs/adr/0002-tool-versions.md (requirement F-7).

The ADR table is the single source of versions. This file only knows how to ask each tool its version.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
ADR = REPO / "docs" / "adr" / "0002-tool-versions.md"

# tool -> (command, regex capturing the version). Tools pinned by file hash (unity) are checked by CMake.
PROBES: dict[str, tuple[list[str], str]] = {
    "python": (["uv", "run", "--frozen", "python", "--version"], r"Python (\d+\.\d+\.\d+)"),
    "uv": (["uv", "--version"], r"uv (\d+\.\d+\.\d+)"),
    "cmake": (["cmake", "--version"], r"cmake version (\d+\.\d+(?:\.\d+)?)"),
    "clang": (["cc", "--version"], r"clang version (\d+\.\d+\.\d+)"),
    "swift": (["swift", "--version"], r"Swift version (\d+\.\d+(?:\.\d+)?)"),
    "node": (["node", "--version"], r"v(\d+\.\d+\.\d+)"),
    "emcc": (["emcc", "--version"], r"emcc \(Emscripten[^)]*\) (\d+\.\d+\.\d+)"),
    "pio": (["pio", "--version"], r"version (\d+\.\d+\.\d+)"),
}
FILE_PINNED = {"unity", "typescript"}  # pinned by hash or lockfile, checked by their own tools


def parse_table(text: str) -> list[tuple[str, str, str]]:
    """Return (tool, rule, version) rows from the ADR table."""
    rows = []
    for line in text.splitlines():
        m = re.match(r"^\|\s*([a-z][\w-]*)\s*\|\s*(==|>=)\s*\|\s*([\d.]+)\s*\|", line)
        if m:
            rows.append(m.groups())
    return rows


def as_tuple(v: str) -> tuple[int, ...]:
    return tuple(int(x) for x in v.split("."))


def satisfies(installed: str, rule: str, wanted: str) -> bool:
    if rule == "==":
        return installed == wanted
    n = max(len(as_tuple(installed)), len(as_tuple(wanted)))
    pad = lambda t: t + (0,) * (n - len(t))  # noqa: E731
    return pad(as_tuple(installed)) >= pad(as_tuple(wanted))


def installed_version(tool: str) -> str | None:
    cmd, pattern = PROBES[tool]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, cwd=REPO, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return None
    m = re.search(pattern, out.stdout + out.stderr)
    return m.group(1) if m else None


def main() -> int:
    problems = []
    for tool, rule, wanted in parse_table(ADR.read_text()):
        if tool in FILE_PINNED:
            continue
        if tool not in PROBES:
            problems.append(f"{tool}: no version probe in tools/versions_check.py")
            continue
        got = installed_version(tool)
        if got is None:
            problems.append(f"{tool}: not installed (ADR 0002 wants {rule} {wanted})")
        elif not satisfies(got, rule, wanted):
            problems.append(f"{tool}: installed {got}, ADR 0002 wants {rule} {wanted}")
        else:
            print(f"{tool} {got} ok")
    for p in problems:
        print(p, file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
