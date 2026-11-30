"""Capture task 2 (CAP-5, CAP-13, CAP-25, CAP-26): the stamped packet file, the session manifest and the label file."""

import copy
import json
import struct
import sys
from pathlib import Path

import pytest

from tb_ml.capture import formats as F

REPO = Path(__file__).resolve().parents[2]
EXAMPLES = REPO / "ml" / "tb_ml" / "capture" / "examples"
sys.path.insert(0, str(REPO / "replay" / "python"))
import tb_replay  # noqa: E402


def load(name: str) -> dict:
    return json.loads((EXAMPLES / name).read_text())


def fixture_records(name: str) -> list[bytes]:
    data = (REPO / "fixtures" / f"{name}.bin").read_bytes()
    out, at = [], 0
    while at < len(data):
        (n,) = struct.unpack_from("<H", data, at)
        out.append(data[at + 2 : at + 2 + n])
        at += 2 + n
    return out


# ---- stamped packet file (Property 5) ----------------------------------------------------------------------------
def test_a_stamped_copy_strips_back_to_the_exact_fixture_and_replays_to_its_golden_log(tmp_path):
    msgs = fixture_records("indoor_fh_8")
    stamped = tmp_path / "racket.rkstamp"
    F.write_stamped(stamped, ((1_000_000_000 + i * 33_000_000, m) for i, m in enumerate(msgs)))
    plain = tmp_path / "plain.bin"
    assert F.strip(stamped, plain) == len(msgs)
    assert plain.read_bytes() == (REPO / "fixtures" / "indoor_fh_8.bin").read_bytes()
    golden = (REPO / "fixtures" / "indoor_fh_8.golden.txt").read_text().splitlines()
    assert tb_replay.replay(plain) == golden


def test_stamps_come_back_exactly_and_in_order(tmp_path):
    p = tmp_path / "s.rkstamp"
    recs = [(5, b"\x01abc"), (2**63 + 7, b"\x20"), (9, bytes(range(1, 200)))]
    F.write_stamped(p, recs)
    assert list(F.read_stamped(p)) == recs


def test_a_file_cut_off_mid_record_keeps_every_whole_record(tmp_path):
    p = tmp_path / "s.rkstamp"
    F.write_stamped(p, [(1, b"\x01aa"), (2, b"\x01bb"), (3, b"\x01cc")])
    p.write_bytes(p.read_bytes()[:-2])  # the app died while writing the last record
    assert list(F.read_stamped(p)) == [(1, b"\x01aa"), (2, b"\x01bb")]


def test_a_plain_replay_file_is_refused_not_misread(tmp_path):
    with pytest.raises(F.FormatError):
        list(F.read_stamped(REPO / "fixtures" / "indoor_fh_8.bin"))


def test_bad_records_are_refused_on_write(tmp_path):
    with pytest.raises(F.FormatError):
        F.write_stamped(tmp_path / "x", [(1, b"")])
    with pytest.raises(F.FormatError):
        F.write_stamped(tmp_path / "x", [(-1, b"\x01")])


# ---- session manifest (CAP-13) -----------------------------------------------------------------------------------
def test_the_example_manifest_is_valid():
    assert F.manifest_problems(load("session.manifest.json")) == []


@pytest.mark.parametrize("field", ["session_id", "racket", "video", "audio", "clock", "balls", "setup", "storage",
                                   "players", "files", "shot_counts", "raw", "app_version", "device", "status"])
def test_a_manifest_missing_a_required_field_is_refused(field):
    m = load("session.manifest.json")
    del m[field]
    problems = F.manifest_problems(m)
    assert problems and any(field in p for p in problems)


@pytest.mark.parametrize("path,value", [
    (("video", "shutter_s"), 1 / 1000),            # slower than 1/2000 s (CAP-3)
    (("video", "fps_nominal"), 120),
    (("video", "focus_locked"), False),
    (("video", "white_balance_locked"), False),
    (("audio", "processing_off"), False),
    (("racket", "scales", "gyro_range_dps"), 0),
    (("files", 0, "sha256"), "xyz"),
])
def test_a_manifest_that_breaks_a_capture_rule_is_refused(path, value):
    m = load("session.manifest.json")
    node = m
    for k in path[:-1]:
        node = node[k]
    node[path[-1]] = value
    assert F.manifest_problems(m)


def test_a_fitted_clock_block_is_accepted_and_a_half_filled_one_is_not():
    m = load("session.manifest.json")
    m["clock"] = {"offset_s": 0.012, "drift_ppm": 21.5, "points_used": 300, "residual_rms_s": 0.0007, "status": "ok"}
    assert F.manifest_problems(m) == []
    del m["clock"]["drift_ppm"]
    assert F.manifest_problems(m)


# ---- label file (Property 3: failed labels hold no number) -------------------------------------------------------
def test_the_example_labels_are_valid():
    assert F.labels_problems(load("labels.json")) == []


@pytest.mark.parametrize("kind,field,value", [
    ("ball_speed", "speed_mps", 20.0),
    ("ball_spin", "rate_rads", 300.0),
    ("ball_spin", "axis_camera", [0, 1, 0]),
    ("impact_location", "along_m", 0.01),
    ("impact_location", "across_m", -0.02),
])
def test_a_failed_label_that_still_holds_a_number_is_refused(kind, field, value):
    labels = load("labels.json")
    shot = labels["shots"][0]
    if kind == "ball_speed":  # make the speed label a failed one first
        shot[kind] = {"status": "failed", "speed_mps": None, "sigma_mps": None, "confidence": 0, "reason": "ball_lost"}
    assert F.labels_problems(labels) == []
    shot[kind][field] = value
    assert F.labels_problems(labels)


def test_a_failed_label_without_a_reason_or_an_ok_label_with_one_is_refused():
    labels = load("labels.json")
    bad = copy.deepcopy(labels)
    bad["shots"][0]["impact_location"]["reason"] = None
    assert F.labels_problems(bad)
    bad = copy.deepcopy(labels)
    bad["shots"][0]["ball_speed"]["reason"] = "ball_lost"
    assert F.labels_problems(bad)


def test_a_reason_outside_the_fixed_list_and_a_confidence_outside_0_to_1_are_refused():
    labels = load("labels.json")
    bad = copy.deepcopy(labels)
    bad["shots"][0]["impact_location"]["reason"] = "it did not work"
    assert F.labels_problems(bad)
    bad = copy.deepcopy(labels)
    bad["shots"][0]["ball_speed"]["confidence"] = 1.5
    assert F.labels_problems(bad)
