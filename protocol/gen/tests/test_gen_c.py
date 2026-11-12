"""Generated C compiles warning-free under sanitizers and round-trips (requirements P-2, P-3, P-10)."""

import shutil
import subprocess
from pathlib import Path

import pytest

from tb_protogen import gen_c
from tb_protogen.model import build
from test_validate import BASE

HERE = Path(__file__).parent
# Same flags as core/CMakeLists.txt (F-3, F-4).
FLAGS = ["-std=c11", "-Wall", "-Wextra", "-Wpedantic", "-Werror", "-Wshadow", "-Wdouble-promotion",
         "-Wstrict-prototypes", "-fsanitize=address,undefined", "-fno-sanitize-recover=all", "-g"]


def write_generated(out: Path) -> None:
    for rel, text in gen_c.emit(build(BASE, "0" * 64)).items():
        p = out / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)


@pytest.mark.skipif(shutil.which("cc") is None, reason="no C compiler")
def test_generated_c_compiles_and_roundtrips(tmp_path):
    write_generated(tmp_path)
    exe = tmp_path / "roundtrip"
    cmd = ["cc", *FLAGS, "-I", str(tmp_path / "include"), "-I", str(tmp_path / "include/tb_proto"),
           str(tmp_path / "src/tb_proto.c"),
           str(HERE / "c_roundtrip.c"), "-lm", "-o", str(exe)]
    build_res = subprocess.run(cmd, capture_output=True, text=True)
    assert build_res.returncode == 0, build_res.stderr
    run = subprocess.run([str(exe)], capture_output=True, text=True)
    assert run.returncode == 0, run.stdout + run.stderr
    assert "c roundtrip ok" in run.stdout


def test_banner_and_hash():
    files = gen_c.emit(build(BASE, "ab" * 32))
    for text in files.values():
        assert text.startswith("/* GENERATED, DO NOT EDIT.")
        assert "ab" * 32 in text


def test_output_is_deterministic():
    assert gen_c.emit(build(BASE, "0" * 64)) == gen_c.emit(build(BASE, "0" * 64))
