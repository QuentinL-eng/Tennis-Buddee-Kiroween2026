"""Tests for tools/deps_check.py (requirement F-10)."""

from pathlib import Path

import pytest

from tools import deps_check as dc

CHECKER = dc.load_checker()


def write(repo: Path, rel: str, text: str) -> Path:
    p = repo / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)
    return p


def reasons(repo: Path, rel: str, text: str) -> list[str]:
    return [v.reason for v in CHECKER.check_file(write(repo, rel, text), repo)]


def test_table_read_from_structure_md():
    allowed = dc.parse_structure(dc.STRUCTURE.read_text())
    assert allowed["core"] == set()
    assert allowed["firmware"] == {"core", "protocol/generated"}
    assert allowed["apple/App"] == allowed["apple/Watch"] == {"apple/RacketKit", "apple/AgentKit"}
    # Nothing may depend on App or rig.
    assert not any("apple/App" in deps or "rig" in deps for deps in allowed.values())


def test_rules_yaml_names_only_known_packages():
    dc.load_checker()  # raises on an unknown package


@pytest.mark.parametrize("rel,text", [
    ("core/src/units.c", '#include <stdint.h>\n#include <math.h>\n#include "rk/units.h"\n'),
    ("firmware/components/pipeline/pipeline.c", '#include "rk/impact.h"\n#include "tb_proto/shot.h"\n'),
    ("firmware/components/link/link.c", '#include "host/ble_hs.h"\n'),
    ("firmware/components/drivers_lsm6dsv320x/imu.c", '#include "driver/i2c_master.h"\n'),
    ("apple/RacketKit/Sources/RacketKit/A.swift", "import Foundation\nimport CCore\nimport TBProtocol\n"),
    ("apple/App/Live/LiveView.swift", "import SwiftUI\nimport RacketKit\n@testable import AgentKit\n"),
    ("ml/train.py", "import numpy\nfrom tb_core import units\nimport tb_proto.decode\n"),
    ("web/src/main.ts", "import * as THREE from 'three'\nimport { decode } from '@tb/proto'\n"),
])
def test_allowed_imports_pass(tmp_path, rel, text):
    assert reasons(tmp_path, rel, text) == []


@pytest.mark.parametrize("rel,text,expected", [
    ("core/src/x.c", '#include "tb_proto/shot.h"\n', "core may not depend on protocol/generated"),
    ("core/src/x.c", "#include <stdio.h>\n", "core may include only libc headers"),
    ("core/src/x.c", '#include "freertos/FreeRTOS.h"\n', "core may include only libc headers"),
    ("firmware/components/pipeline/p.c", '#include "host/ble_hs.h"\n', "only module that includes BLE"),
    ("firmware/components/sampling/s.c", '#include "driver/i2c_master.h"\n', "only drivers touch"),
    ("firmware/components/backlog/b.c", '#include "esp_partition.h"\n', "storage interface"),
    ("apple/RacketKit/Sources/A.swift", "import AgentKit\n", "may not depend on apple/AgentKit"),
    ("apple/App/Live/V.swift", "import CCore\n", "apple/App may not depend on core"),
    ("apple/Glasses/H.swift", "import AgentKit\n", "apple/Glasses may not depend on apple/AgentKit"),
    ("ml/train.py", "from tb_rig import arm\n", "ml may not depend on rig"),
    ("agent/gen.py", "import tb_ml\n", "agent may not depend on ml"),
    ("web/src/a.ts", "import x from '../../rig/cam.js'\n", "web may not depend on rig"),
    ("web/src/a.ts", "const p = require('@tb/core')\n", None),
])
def test_forbidden_imports_fail(tmp_path, rel, text, expected):
    if rel.startswith("web/src/a.ts") and "../../rig" in text:
        write(tmp_path, "rig/cam.js", "")
    got = reasons(tmp_path, rel, text)
    if expected is None:
        assert got == []
    else:
        assert len(got) == 1 and expected in got[0], got


@pytest.mark.parametrize("rel,text,bad", [
    ("firmware/components/pipeline/p.c", "static volatile bool shot_ready;\n", True),
    ("firmware/main/main.c", "volatile int x;\n", True),
    ("firmware/components/drivers_lsm6dsv320x/imu.c", "volatile uint32_t *reg;\n", False),
    ("firmware/components/pipeline/p.c", "/* no volatile flags here */\nint x;\n", False),
    ("firmware/components/pipeline/p.c", 'const char *s = "volatile";\n', False),
    ("core/tests/canary/x.c", "volatile int x;\n", False),
])
def test_volatile_only_in_drivers(tmp_path, rel, text, bad):
    got = reasons(tmp_path, rel, text)
    assert (len(got) == 1 and "volatile" in got[0]) if bad else got == []


def test_core_tests_may_use_stdlib(tmp_path):
    assert reasons(tmp_path, "core/tests/t.c", "#include <stdlib.h>\n#include <stdio.h>\n") == []


def test_core_tests_still_bound_by_package_edges(tmp_path):
    got = reasons(tmp_path, "core/tests/t.c", '#include "tb_proto/shot.h"\n')
    assert got == ["core may not depend on protocol/generated (structure.md)"]


def test_relative_include_into_other_package(tmp_path):
    write(tmp_path, "apple/App/secret.h", "")
    got = reasons(tmp_path, "core/src/x.c", '#include "../../apple/App/secret.h"\n')
    assert any("core may not depend on apple/App" in r for r in got)


def test_file_outside_packages_is_ignored(tmp_path):
    assert reasons(tmp_path, "docs/x.py", "import tb_rig\n") == []


def test_real_repo_passes():
    files = list(dc.source_files(dc.REPO))
    assert [str(v) for f in files for v in CHECKER.check_file(f, dc.REPO)] == []
