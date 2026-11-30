"""Build the cffi extension tb_core._native from core/src (requirement C-12).

API mode: the extension is compiled against the real headers, so the compiler checks every struct layout.
The cdef is produced by preprocessing core's own public headers (system headers stubbed out), so no C
declaration is copied by hand. Run: `make py-core` (or python core/bindings/python/tb_core/_build.py).
"""

from __future__ import annotations

import subprocess
import tempfile
from pathlib import Path

from cffi import FFI

HERE = Path(__file__).resolve().parent
CORE = HERE.parents[2]
INCLUDE = CORE / "include"
HEADERS = ["rk/status.h", "rk/units.h", "rk/frame.h", "rk/orient.h", "rk/impact.h", "rk/window.h", "rk/tap.h",
           "rk/pipeline.h", "rk/shot.h", "rk/crc32.h", "rk/clock.h", "rk/version.h"]
SOURCES = sorted(str(p) for p in (CORE / "src").glob("*.c"))


def cdef_text() -> str:
    """Preprocess our headers with empty stand-ins for <stdint.h>/<stdbool.h> (cffi knows those types)."""
    with tempfile.TemporaryDirectory() as stub:
        for name in ("stdint.h", "stdbool.h", "stddef.h"):
            (Path(stub) / name).write_text("")
        src = "\n".join(f'#include "{h}"' for h in HEADERS)
        out = subprocess.run(
            ["cc", "-E", "-P", "-nostdinc", "-I", stub, "-I", str(INCLUDE), "-D_Static_assert(a,b)=", "-x", "c", "-"],
            input=src, capture_output=True, text=True, check=True).stdout
    # cffi's parser does not take integer suffixes in constant expressions
    import re
    return re.sub(r"\b(\d+)[uU]\b", r"\1", out)


def builder() -> FFI:
    ffi = FFI()
    ffi.cdef(cdef_text())
    ffi.set_source("tb_core._native", "\n".join(f'#include "{h}"' for h in HEADERS),
                   sources=SOURCES, include_dirs=[str(INCLUDE)],
                   extra_compile_args=["-std=c11", "-O2", "-ffp-contract=off",  # ADR 0006
                                       "-Wall", "-Wextra", "-Werror", "-Wno-unused-parameter",
                                       "-Wno-unreachable-code"])
    return ffi


if __name__ == "__main__":
    builder().compile(tmpdir=str(HERE.parent), verbose=False)
    print(f"built tb_core._native in {HERE}")
