"""Tap gestures on real data (firmware task 14, FW-12). Reads the golden replay logs (`make golden` keeps them equal
to what core produces in C, Python and Swift).

Negative: no swing, ball-hit or robot fixture may produce a tap event. Positive: the real jolts in taps_real_jolts,
laid out as a known single/double/triple pattern, come back as that pattern. The layout is synthetic (no labelled
gesture session exists yet), so the floor below is today's measured result, not an accuracy claim: one double
loses a tap when its capture is resampled from ~5.8 kHz to 1 kHz."""

import json
from pathlib import Path

FIXTURES = Path(__file__).resolve().parents[2] / "fixtures"
TAP_FIXTURE = "taps_real_jolts"
MIN_PATTERN_MATCH = 22  # of 23 gestures, measured 2026-11-12


def taps(name: str) -> list[int]:
    lines = (FIXTURES / f"{name}.golden.txt").read_text().splitlines()
    return [int(ln.split()[2]) for ln in lines if ln.startswith("tap ")]


def test_swings_hits_and_robot_runs_make_no_taps():
    others = [p.name.removesuffix(".golden.txt") for p in FIXTURES.glob("*.golden.txt")
              if not p.name.startswith(TAP_FIXTURE) and ".shots." not in p.name]
    assert {"room_labeled_22", "indoor_fh_8", "court_20261104_210141", "robot_static_074",
            "robot_air_forehand_fast_026"} <= set(others)
    for name in others:
        assert taps(name) == [], f"{name} produced tap events"


def test_real_jolts_come_back_as_the_laid_out_gestures():
    pattern = json.loads((FIXTURES / f"{TAP_FIXTURE}.manifest.json").read_text())["tap_pattern"]
    got = taps(TAP_FIXTURE)
    assert len(got) == len(pattern), (got, pattern)  # one event per gesture: none split, none lost
    match = sum(g == p for g, p in zip(got, pattern))
    assert match >= MIN_PATTERN_MATCH, (match, got, pattern)
    assert all(1 <= g <= 3 for g in got)
