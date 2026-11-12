"""Partition table rules (firmware task 21, FW-29)."""

import pytest

from tools import check_partitions as cp

GOOD = cp.CSV.read_text()


def test_committed_table_passes():
    assert cp.check(cp.parse(GOOD)) == []


def test_backlog_meets_capacity():
    b = next(p for p in cp.parse(GOOD) if p.name == "backlog")
    assert b.size // cp.BACKLOG_SLOT >= 117


@pytest.mark.parametrize("old,new,expected", [
    ("ota_1,      app,  ota_1,    0x180000, 0x160000", "ota_1,      app,  ota_1,    0x180000, 0x150000", "differ in size"),
    ("ota_0,      app,  ota_0,    0x20000,  0x160000", "ota_0,      app,  ota_0,    0x21000,  0x160000", "64 KB aligned"),
    ("backlog,    data, 0x40,     0x2F0000, 0x110000", "backlog,    data, 0x40,     0x2F0000, 0xE0000", "needs 117"),
    ("backlog,    data, 0x40,     0x2F0000, 0x110000", "backlog,    data, 0x40,     0x2F0000, 0x120000", "beyond 4 MB"),
    ("coredump,   data, coredump, 0x2E0000, 0x10000", "coredump,   data, coredump, 0x2D0000, 0x20000", "overlaps"),
    ("coredump,   data, coredump, 0x2E0000, 0x10000\n", "", "missing partition coredump"),
])
def test_broken_tables_fail(old, new, expected):
    assert old in GOOD
    errs = cp.check(cp.parse(GOOD.replace(old, new)))
    assert any(expected in e for e in errs), errs
