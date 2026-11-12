"""Tests for tools/versions_check.py (requirement F-7)."""

import pytest

from tools import versions_check as vc


def test_adr_table_parses_and_every_tool_has_a_probe():
    rows = vc.parse_table(vc.ADR.read_text())
    tools = {t for t, _, _ in rows}
    assert {"python", "clang", "swift"} <= tools
    assert tools - vc.FILE_PINNED <= set(vc.PROBES)


@pytest.mark.parametrize("installed,rule,wanted,ok", [
    ("3.12.13", "==", "3.12.13", True),
    ("3.12.14", "==", "3.12.13", False),
    ("4.4.5", ">=", "3.25", True),
    ("3.24.9", ">=", "3.25", False),
    ("3.25", ">=", "3.25.0", True),
])
def test_satisfies(installed, rule, wanted, ok):
    assert vc.satisfies(installed, rule, wanted) is ok
