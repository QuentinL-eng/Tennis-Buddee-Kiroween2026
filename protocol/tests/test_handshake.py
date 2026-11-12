"""Version handshake (requirement P-8): every client refuses a racket with a different protocol major."""

import json
import shutil
import subprocess

import pytest
import tb_proto

from toolchain import C_FLAGS, GEN, HAVE_CC, HAVE_SWIFT, HAVE_TS, TS_OPTIONS, TSC

OTHER_MAJOR = tb_proto.MAJOR + 1


def test_python_accepts_same_major_any_minor():
    tb_proto.check_compatible(tb_proto.Status(protocol_major=tb_proto.MAJOR, protocol_minor=tb_proto.MINOR + 3))


@pytest.mark.parametrize("major", [0, tb_proto.MAJOR - 1, OTHER_MAJOR])
def test_python_refuses_other_major(major):
    with pytest.raises(tb_proto.ProtoError) as e:
        tb_proto.check_compatible(tb_proto.Status(protocol_major=major))
    assert e.value.code == "ERR_VERSION"


@pytest.mark.skipif(not HAVE_CC, reason="no C compiler")
def test_c(tmp_path):
    src = tmp_path / "hs.c"
    src.write_text(f"""#include "tb_proto/tb_proto.h"
#include <string.h>
int main(void)
{{
    tb_status_t s;
    memset(&s, 0, sizeof s);
    s.protocol_major = TB_PROTO_MAJOR;
    s.protocol_minor = TB_PROTO_MINOR + 3;
    if (tb_check_compatible(&s) != TB_OK) return 1;
    s.protocol_major = {OTHER_MAJOR};
    return tb_check_compatible(&s) == TB_ERR_VERSION ? 0 : 2;
}}
""")
    exe = tmp_path / "hs"
    res = subprocess.run(["cc", *C_FLAGS, "-I", str(GEN / "c/include"), str(GEN / "c/src/tb_proto.c"), str(src),
                          "-o", str(exe)], capture_output=True, text=True)
    assert res.returncode == 0, res.stderr
    assert subprocess.run([str(exe)]).returncode == 0


@pytest.mark.skipif(not HAVE_SWIFT, reason="no Swift compiler")
def test_swift(tmp_path):
    main = tmp_path / "main.swift"
    main.write_text(f"""import Foundation
try! TBProto.checkCompatible(Status(protocolMajor: UInt8(TBProto.major), protocolMinor: UInt8(TBProto.minor + 3)))
do {{
    try TBProto.checkCompatible(Status(protocolMajor: {OTHER_MAJOR}))
    exit(1)
}} catch let e as ProtoError {{
    exit(e.code == "ERR_VERSION" ? 0 : 2)
}}
""")
    exe = tmp_path / "hs"
    res = subprocess.run(["swiftc", "-swift-version", "6", str(GEN / "swift/TBProtocol/TBProtocol.swift"), str(main),
                          "-o", str(exe)], capture_output=True, text=True, timeout=600)
    assert res.returncode == 0, res.stderr[-2000:]
    assert subprocess.run([str(exe)]).returncode == 0


@pytest.mark.skipif(not HAVE_TS, reason="node or typescript missing")
def test_ts(tmp_path):
    shutil.copy(GEN / "ts/tb_proto.ts", tmp_path / "tb_proto.ts")
    status = json.dumps(dict(zip(["protocolMajor", "protocolMinor"], [0, 0])))  # overridden below
    (tmp_path / "hs.test.ts").write_text(f"""import assert from "node:assert/strict";
import {{ test }} from "node:test";
import {{ MAJOR, MINOR, ProtoError, Status, checkCompatible }} from "./tb_proto.ts";

const base: Status = Status.decode(Status.encode({{ ...Status.decode(Uint8Array.from([{
        ", ".join(str(b) for b in tb_proto.Status().encode())}])), ...{status} }}));

test("same major, newer minor is accepted", () => {{
  checkCompatible({{ ...base, protocolMajor: MAJOR, protocolMinor: MINOR + 3 }});
}});

test("other major is refused", () => {{
  assert.throws(() => checkCompatible({{ ...base, protocolMajor: {OTHER_MAJOR} }}),
    (e: unknown) => e instanceof ProtoError && e.code === "ERR_VERSION");
}});
""")
    (tmp_path / "tsconfig.json").write_text(json.dumps({"compilerOptions": TS_OPTIONS, "include": ["*.ts"]}))
    tc = subprocess.run([str(TSC), "-p", str(tmp_path)], capture_output=True, text=True)
    assert tc.returncode == 0, tc.stdout + tc.stderr
    run = subprocess.run(["node", "--test", str(tmp_path / "hs.test.ts")], capture_output=True, text=True)
    assert run.returncode == 0, run.stdout[-2000:] + run.stderr
