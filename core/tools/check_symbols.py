"""Check a built core library for heap use and mutable global state (requirement C-1).

Reads the compiled symbols (not the source text), so macros and comments cannot hide anything:
- no undefined reference to malloc, calloc, realloc, free or aligned_alloc;
- no symbol in a writable data section (globals or function-local statics that are not const).
Usage: check_symbols.py <lib or object> ...
"""

from __future__ import annotations

import platform
import re
import subprocess
import sys

HEAP = {"malloc", "calloc", "realloc", "free", "aligned_alloc", "posix_memalign"}
# ADR 0006: libm transcendentals differ across platforms and -O levels; core uses its own (src/fmath.c).
# sqrtf/fabsf stay allowed: IEEE requires them to be exact, so every platform agrees.
_TRIG = ["sin", "cos", "tan", "asin", "acos", "atan", "atan2", "exp", "exp2", "log", "log2", "log10", "pow",
         "sinh", "cosh", "tanh", "sincos", "fmod", "cbrt", "hypot"]
LIBM = {n + suffix for n in _TRIG for suffix in ("", "f")} | {"__sincosf_stret", "__sincos_stret"}
# Writable sections. Mach-O names from `nm -m`; ELF uses the nm type letters b, B, d, D, C.
MACHO_WRITABLE = {"(__DATA,__data)", "(__DATA,__bss)", "(__DATA,__common)"}
ELF_WRITABLE = set("bBdDC")


def problems_in(path: str) -> list[str]:
    out: list[str] = []
    if platform.system() == "Darwin":
        text = subprocess.run(["nm", "-m", path], capture_output=True, text=True, check=True).stdout
        for line in text.splitlines():
            name = line.split()[-1] if line.split() else ""
            plain = name.lstrip("_")
            if "(undefined)" in line and plain in HEAP:
                out.append(f"{path}: calls {plain}()")
            elif "(undefined)" in line and (plain in LIBM or plain.lstrip("_") in LIBM):
                out.append(f"{path}: calls libm {plain}() (use src/fmath.c, ADR 0006)")
            elif any(sec in line for sec in MACHO_WRITABLE) or "(common)" in line:
                out.append(f"{path}: mutable global/static {plain}")
    else:
        text = subprocess.run(["nm", "-P", path], capture_output=True, text=True, check=True).stdout
        for line in text.splitlines():
            parts = line.split()
            if len(parts) < 2 or parts[0].endswith(":"):
                continue
            name, kind = parts[0], parts[1]
            if kind == "U" and name in HEAP:
                out.append(f"{path}: calls {name}()")
            elif kind == "U" and name in LIBM:
                out.append(f"{path}: calls libm {name}() (use src/fmath.c, ADR 0006)")
            elif kind in ELF_WRITABLE:
                out.append(f"{path}: mutable global/static {name}")
    return sorted(set(out), key=out.index)


def main(argv: list[str]) -> int:
    if not argv:
        print(__doc__, file=sys.stderr)
        return 2
    problems = [p for path in argv for p in problems_in(path)]
    for p in problems:
        print(re.sub(r"^.*/", "", p), file=sys.stderr)
    if problems:
        return 1
    print(f"core symbols ok: no heap, no mutable globals ({len(argv)} file(s))")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
