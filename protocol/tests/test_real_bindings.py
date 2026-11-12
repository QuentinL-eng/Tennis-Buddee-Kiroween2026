"""The committed bindings for racket.proto.yaml compile cleanly in every language (protocol task 8)."""

import json
import shutil
import subprocess

import pytest
import tb_proto

from toolchain import C_FLAGS, GEN, HAVE_CC, HAVE_SWIFT, HAVE_TS, TS_OPTIONS, TSC


@pytest.mark.skipif(not HAVE_CC, reason="no C compiler")
def test_c_compiles(tmp_path):
    res = subprocess.run(["cc", *C_FLAGS, "-c", "-I", str(GEN / "c/include"), str(GEN / "c/src/tb_proto.c"),
                          "-o", str(tmp_path / "tb_proto.o")], capture_output=True, text=True)
    assert res.returncode == 0, res.stderr


@pytest.mark.skipif(not HAVE_SWIFT, reason="no Swift compiler")
def test_swift_compiles(tmp_path):
    res = subprocess.run(["swiftc", "-warnings-as-errors", "-swift-version", "6", "-parse-as-library",
                          "-emit-library", str(GEN / "swift/TBProtocol/TBProtocol.swift"),
                          "-o", str(tmp_path / "libTBProtocol.dylib")],
                         capture_output=True, text=True, timeout=600)
    assert res.returncode == 0, res.stderr


@pytest.mark.skipif(not HAVE_TS, reason="node or typescript missing")
def test_ts_typechecks(tmp_path):
    shutil.copy(GEN / "ts/tb_proto.ts", tmp_path / "tb_proto.ts")
    (tmp_path / "tsconfig.json").write_text(json.dumps({"compilerOptions": TS_OPTIONS, "include": ["*.ts"]}))
    res = subprocess.run([str(TSC), "-p", str(tmp_path)], capture_output=True, text=True)
    assert res.returncode == 0, res.stdout + res.stderr


def test_python_version_constants():
    assert (tb_proto.MAJOR, tb_proto.MINOR) == (2, 0)
    assert len(tb_proto.SCHEMA_SHA256) == 64
