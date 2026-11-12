"""Every language decodes the shared golden vectors to identical values (requirement P-10)."""

import json
import shutil
import subprocess

import pytest
import tb_proto

import conformance
import make_vectors
from toolchain import C_FLAGS, GEN, HAVE_CC, HAVE_SWIFT, HAVE_TS, TS_OPTIONS, TSC


def test_vectors_file_is_current():
    assert make_vectors.VECTORS.read_text() == make_vectors.render(), "run `make vectors`"


def test_every_message_has_a_vector_and_every_variant_case_is_covered():
    schema, vectors = conformance.load()
    assert {m.name for m in schema.messages} <= {v["message"] for v in vectors}
    seen = {(v["message"], k, x["case"]) for v in vectors for k, x in v["value"].items()
            if isinstance(x, dict) and "case" in x}
    for m in schema.messages:
        for f in m.fields:
            for c in f.cases:
                assert (m.name, f.name, c.name) in seen, f"no vector for {m.name}.{f.name}={c.name}"


def test_python_decodes_vectors():
    _, vectors = conformance.load()
    for v in vectors:
        b = bytes.fromhex(v["hex"])
        m = tb_proto.decode_any(b)
        assert type(m).__name__ == v["message"]
        assert m.encode() == b, v["name"]


@pytest.mark.skipif(not HAVE_CC, reason="no C compiler")
def test_c_decodes_vectors(tmp_path):
    src = tmp_path / "vectors.c"
    src.write_text(conformance.c_program())
    exe = tmp_path / "vectors"
    res = subprocess.run(["cc", *C_FLAGS, "-I", str(GEN / "c/include"), str(GEN / "c/src/tb_proto.c"), str(src),
                          "-o", str(exe)], capture_output=True, text=True)
    assert res.returncode == 0, res.stderr
    run = subprocess.run([str(exe)], capture_output=True, text=True)
    assert run.returncode == 0, run.stdout + run.stderr


@pytest.mark.skipif(not HAVE_SWIFT, reason="no Swift compiler")
def test_swift_decodes_vectors(tmp_path):
    main = tmp_path / "main.swift"
    main.write_text(conformance.swift_program())
    exe = tmp_path / "vectors"
    res = subprocess.run(["swiftc", "-swift-version", "6", str(GEN / "swift/TBProtocol/TBProtocol.swift"),
                          str(main), "-o", str(exe)], capture_output=True, text=True, timeout=900)
    assert res.returncode == 0, res.stderr[-3000:]
    run = subprocess.run([str(exe)], capture_output=True, text=True)
    assert run.returncode == 0, run.stdout + run.stderr


@pytest.mark.skipif(not HAVE_TS, reason="node or typescript missing")
def test_ts_decodes_vectors(tmp_path):
    shutil.copy(GEN / "ts/tb_proto.ts", tmp_path / "tb_proto.ts")
    (tmp_path / "vectors.test.ts").write_text(conformance.ts_program())
    (tmp_path / "tsconfig.json").write_text(json.dumps({"compilerOptions": TS_OPTIONS, "include": ["*.ts"]}))
    tc = subprocess.run([str(TSC), "-p", str(tmp_path)], capture_output=True, text=True)
    assert tc.returncode == 0, tc.stdout + tc.stderr
    run = subprocess.run(["node", "--test", str(tmp_path / "vectors.test.ts")], capture_output=True, text=True)
    assert run.returncode == 0, run.stdout[-3000:] + run.stderr
