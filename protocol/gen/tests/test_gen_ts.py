"""Generated TS type-checks under --strict and round-trips (requirements P-2, P-10)."""

import json
import shutil
import subprocess
from pathlib import Path

import pytest

from tb_protogen import gen_ts
from tb_protogen.model import build
from test_validate import BASE

HERE = Path(__file__).parent
REPO = HERE.parents[2]
TSC = REPO / "node_modules" / ".bin" / "tsc"


@pytest.mark.skipif(shutil.which("node") is None or not TSC.exists(), reason="node or typescript missing")
def test_generated_ts_typechecks_and_roundtrips(tmp_path):
    (tmp_path / "tb_proto.ts").write_text(gen_ts.emit(build(BASE, "0" * 64))["tb_proto.ts"])
    shutil.copy(HERE / "ts_roundtrip.test.ts", tmp_path / "roundtrip.test.ts")
    (tmp_path / "tsconfig.json").write_text(json.dumps({"compilerOptions": {
        "strict": True, "noEmit": True, "target": "es2022", "module": "nodenext", "types": ["node"],
        "typeRoots": [str(REPO / "node_modules" / "@types")],
        "allowImportingTsExtensions": True, "erasableSyntaxOnly": True, "noUncheckedIndexedAccess": True,
        "noUnusedLocals": True, "skipLibCheck": True}, "include": ["*.ts"]}))
    tc = subprocess.run([str(TSC), "-p", str(tmp_path)], capture_output=True, text=True)
    assert tc.returncode == 0, tc.stdout + tc.stderr
    run = subprocess.run(["node", "--test", str(tmp_path / "roundtrip.test.ts")], capture_output=True, text=True)
    assert run.returncode == 0, run.stdout + run.stderr


def test_banner_and_hash():
    text = gen_ts.emit(build(BASE, "ef" * 32))["tb_proto.ts"]
    assert text.startswith("// GENERATED, DO NOT EDIT.")
    assert "ef" * 32 in text
