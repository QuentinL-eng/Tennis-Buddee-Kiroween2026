"""The golden logs are not only identical across languages, they are physically sensible (core task 12).
If an algorithm change moves these numbers, update the expectations on purpose, never silently."""

from pathlib import Path

FIXTURES = Path(__file__).resolve().parents[2] / "fixtures"
PRE = 384  # impact position inside a legacy window (RK_WINDOW_PRE_SAMPLES)


def impacts(name: str) -> list[tuple[int, str]]:
    lines = (FIXTURES / f"{name}.golden.txt").read_text().splitlines()
    return [(int(p[1]), p[2]) for p in (line.split() for line in lines) if p[0] == "impact"]


def windows(name: str) -> int:
    return sum(1 for line in (FIXTURES / f"{name}.golden.txt").read_text().splitlines() if line.startswith("window "))


def test_every_indoor_forehand_is_found_at_the_legacy_impact():
    hits = impacts("indoor_fh_8")
    assert windows("indoor_fh_8") == 8 and len(hits) == 8
    assert all(abs(i - PRE) <= 4 and det == "highg_jump" for i, det in hits), hits


def test_court_hits_are_only_at_the_impact_never_elsewhere():
    hits = impacts("court_20261104_210141")
    assert windows("court_20261104_210141") == 45
    assert all(abs(i - PRE) <= 4 for i, _ in hits), hits  # no false hits in the 380 ms of swing before contact
    # 25/45 with the assumed thresholds and no audio in the fixture: a tuning target, not a pass mark
    assert len(hits) == 25


def test_robot_moves_without_a_ball_give_no_impacts():
    assert impacts("robot_static_074") == []
    assert impacts("robot_air_forehand_fast_026") == []
