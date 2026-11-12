"""Generated Swift compiles warning-free and round-trips (requirements P-2, P-10)."""

import shutil
import subprocess
from pathlib import Path

import pytest

from tb_protogen import gen_swift
from tb_protogen.model import build
from test_validate import BASE

HERE = Path(__file__).parent


@pytest.mark.skipif(shutil.which("swiftc") is None, reason="no Swift compiler")
def test_generated_swift_compiles_and_roundtrips(tmp_path):
    files = gen_swift.emit(build(BASE, "0" * 64))
    src = tmp_path / "TBProtocol.swift"
    src.write_text(files["TBProtocol/TBProtocol.swift"])
    main = tmp_path / "main.swift"
    main.write_text("import Foundation\n" + (HERE / "swift_roundtrip.swift").read_text())
    exe = tmp_path / "roundtrip"
    res = subprocess.run(["swiftc", "-warnings-as-errors", "-swift-version", "6", str(src), str(main),
                          "-o", str(exe)], capture_output=True, text=True, timeout=600)
    assert res.returncode == 0, res.stderr
    run = subprocess.run([str(exe)], capture_output=True, text=True)
    assert run.returncode == 0, run.stdout + run.stderr
    assert "swift roundtrip ok" in run.stdout


def test_banner_and_hash():
    text = gen_swift.emit(build(BASE, "cd" * 32))["TBProtocol/TBProtocol.swift"]
    assert text.startswith("// GENERATED, DO NOT EDIT.")
    assert "cd" * 32 in text
