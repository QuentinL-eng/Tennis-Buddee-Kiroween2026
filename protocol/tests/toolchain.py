"""Compilers and flags shared by the conformance tests. Flags match core/CMakeLists.txt (F-3, F-4)."""

import shutil
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
GEN = REPO / "protocol" / "generated"
TSC = REPO / "node_modules" / ".bin" / "tsc"

C_FLAGS = ["-std=c11", "-Wall", "-Wextra", "-Wpedantic", "-Werror", "-Wshadow", "-Wdouble-promotion",
           "-Wstrict-prototypes", "-fsanitize=address,undefined", "-fno-sanitize-recover=all", "-g"]
TS_OPTIONS = {"strict": True, "noEmit": True, "target": "es2022", "module": "nodenext", "erasableSyntaxOnly": True,
              "allowImportingTsExtensions": True, "noUncheckedIndexedAccess": True, "noUnusedLocals": True,
              "skipLibCheck": True, "types": ["node"], "typeRoots": [str(REPO / "node_modules" / "@types")]}

HAVE_CC = shutil.which("cc") is not None
HAVE_SWIFT = shutil.which("swiftc") is not None
HAVE_TS = shutil.which("node") is not None and TSC.exists()
