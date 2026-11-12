"""Tests for tools/fixtures_check.py (requirements F-5, F-6)."""

import hashlib
import json
from pathlib import Path

import pytest

from tools import fixtures_check as fc

SCHEMA = json.loads((fc.FIXTURES / fc.SCHEMA_NAME).read_text())
DATA = b"\x01\x02\x03\x04"


def good_manifest() -> dict:
    return {
        "manifest_version": 1,
        "name": "fh_001",
        "data_file": "fh_001.bin",
        "data_sha256": hashlib.sha256(DATA).hexdigest(),
        "firmware_version": "2.0.0",
        "protocol_version": 2,
        "sample_rate_hz": 1000,
        "scales": {"accel_range_g": 16, "gyro_range_dps": 2000, "highg_range_g": 320},
        "sensor_to_racket": [[0, -1, 0], [-1, 0, 0], [0, 0, -1]],
        "gaps": [],
        "device": "XIAO-C3 #1",
        "app_version": "test",
    }


def write(tmp: Path, manifest: dict | None, data: bytes | None = DATA) -> Path:
    if data is not None:
        (tmp / "fh_001.bin").write_bytes(data)
    if manifest is not None:
        (tmp / "fh_001.manifest.json").write_text(json.dumps(manifest))
    return tmp


def test_good_fixture_passes(tmp_path):
    assert fc.check(write(tmp_path, good_manifest()), SCHEMA) == []


def test_missing_manifest_fails(tmp_path):
    assert fc.check(write(tmp_path, None), SCHEMA) == ["fh_001.bin: no manifest"]


def test_bad_hash_fails(tmp_path):
    problems = fc.check(write(tmp_path, good_manifest(), data=b"changed"), SCHEMA)
    assert problems == ["fh_001.manifest.json: sha256 mismatch for fh_001.bin"]


def test_missing_data_file_fails(tmp_path):
    problems = fc.check(write(tmp_path, good_manifest(), data=None), SCHEMA)
    assert problems == ["fh_001.manifest.json: data file missing: fh_001.bin"]


@pytest.mark.parametrize("field", sorted(SCHEMA["required"]))
def test_each_missing_field_fails(tmp_path, field):
    m = good_manifest()
    del m[field]
    problems = fc.check(write(tmp_path, m), SCHEMA)
    assert any(f"'{field}' is a required property" in p for p in problems)


def test_missing_scale_fails(tmp_path):
    m = good_manifest()
    del m["scales"]["gyro_range_dps"]
    problems = fc.check(write(tmp_path, m), SCHEMA)
    assert any("gyro_range_dps" in p for p in problems)


def test_unknown_field_fails(tmp_path):
    m = good_manifest()
    m["gyro_flag_4000"] = True
    assert fc.check(write(tmp_path, m), SCHEMA) != []


def test_real_fixtures_folder_passes():
    assert fc.check(fc.FIXTURES, SCHEMA) == []
