"""Build the test-only cffi extension `_fwpbt` from the firmware host modules plus pbt_shim.c (firmware design:
Correctness properties). No firmware source is copied or changed: the module .c files are compiled as they are.
The cdef is pbt_shim.h, preprocessed. Built on demand by conftest.py into this folder (gitignored `_fw*`).
"""

from __future__ import annotations

import re
import subprocess
import tempfile
from pathlib import Path

from cffi import FFI

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
COMP = REPO / "firmware" / "components"
MODULE_SOURCES = ["ringbuf/ringbuf.c", "sampling/sampling.c", "storage/storage.c", "storage/storage_fake.c",
                  "backlog/backlog.c", "link/link_sm.c", "extension/extension.c"]
INCLUDES = [HERE, REPO / "core" / "include", REPO / "protocol" / "generated" / "c" / "include",
            *sorted(p for p in COMP.glob("*/include"))]


def cdef_text() -> str:
    with tempfile.TemporaryDirectory() as stub:
        for name in ("stdint.h", "stdbool.h", "stddef.h"):
            (Path(stub) / name).write_text("")
        out = subprocess.run(["cc", "-E", "-P", "-nostdinc", "-I", stub, str(HERE / "pbt_shim.h")],
                             capture_output=True, text=True, check=True).stdout
    return re.sub(r"\b(\d+)[uU]\b", r"\1", out)


def sources() -> list[str]:
    shims = sorted(str(p) for p in HERE.glob("pbt_*.c"))
    return shims + [str(COMP / s) for s in MODULE_SOURCES] + sorted(str(p) for p in (REPO / "core" / "src").glob("*.c")) \
        + [str(REPO / "protocol" / "generated" / "c" / "src" / "tb_proto.c")]


def builder() -> FFI:
    ffi = FFI()
    ffi.cdef(cdef_text())
    ffi.set_source("_fwpbt", '#include "pbt_shim.h"', sources=sources(), include_dirs=[str(p) for p in INCLUDES],
                   extra_compile_args=["-std=c11", "-O1", "-g", "-ffp-contract=off", "-Wall", "-Wextra", "-Werror",
                                       "-Wno-unused-parameter", "-Wno-unused-function"])
    return ffi


def build() -> Path:
    return Path(builder().compile(tmpdir=str(HERE), verbose=False))


if __name__ == "__main__":
    print(f"built {build()}")
