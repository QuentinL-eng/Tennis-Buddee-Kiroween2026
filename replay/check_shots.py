"""Shot-analysis regression (firmware task 13): run build/replay/shots on every fixture and compare with
fixtures/<name>.shots.golden.txt; for fixtures with hand labels, also score the stroke type.

    python replay/check_shots.py [--update] [--shots build/replay/shots]

The room_labeled_22 score is IN-SAMPLE (the old rules were tuned on that session), so it guards against
regressions only; the floor below is today's measured result, not an accuracy claim.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
FIXTURES = REPO / "fixtures"
# measured 2026-11-12 on room_labeled_22: 19 of 22 hits analysable (3 lost too many samples just before contact),
# 18 of those 19 typed as labelled. Raising it is welcome; lowering it needs a reason in the commit.
MIN_CORRECT = {"room_labeled_22": 18}
MAX_UNANALYSED = {"room_labeled_22": 3}
# fixtures whose every hit has one known stroke (manifest notes): indoor_fh_8 = 8 forehands, user-labelled, recorded
# after the old rules were tuned (held out)
ALL_SAME = {"indoor_fh_8": ("FH", 8)}


def run(shots: Path, fixture: Path) -> str:
    return subprocess.run([str(shots), str(fixture)], capture_output=True, text=True, check=True).stdout


def score(name: str, log: str) -> list[str]:
    manifest = json.loads((FIXTURES / f"{name}.manifest.json").read_text())
    labels = manifest.get("labels")
    if name in ALL_SAME:
        want, count = ALL_SAME[name]
        got = [ln.split()[3] for ln in log.splitlines() if ln.startswith("shot ")]
        right = sum(g == want for g in got)
        print(f"{name}: {right}/{len(got)} typed {want} (held out)")
        return [] if len(got) == count and right == count else [f"{name}: {right}/{len(got)} typed {want}"]
    if not labels:
        return []
    lines = [ln.split() for ln in log.splitlines() if ln.startswith("shot ")]
    problems = []
    if len(lines) != len(labels):
        return [f"{name}: {len(lines)} hits analysed, {len(labels)} labels"]
    right = none = 0
    rows = []
    for parts, lab in zip(lines, labels):
        got = parts[3]
        if got == "none":
            none += 1
        elif got == lab["label"]:
            right += 1
        rows.append(f"{lab['label']}->{got}")
    print(f"{name}: {right}/{len(labels) - none} typed as labelled, {none} not analysable  [{' '.join(rows)}]")
    if right < MIN_CORRECT.get(name, 0):
        problems.append(f"{name}: {right} correct, floor is {MIN_CORRECT[name]}")
    if none > MAX_UNANALYSED.get(name, len(labels)):
        problems.append(f"{name}: {none} not analysable, ceiling is {MAX_UNANALYSED[name]}")
    return problems


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--shots", type=Path, default=REPO / "build" / "replay" / "shots")
    ap.add_argument("--update", action="store_true", help="rewrite the golden files (review the diff)")
    a = ap.parse_args()
    problems = []
    for fx in sorted(FIXTURES.glob("*.bin")):
        name = fx.stem
        log = run(a.shots, fx)
        golden = FIXTURES / f"{name}.shots.golden.txt"
        if a.update:
            golden.write_text(log)
        elif not golden.exists():
            problems.append(f"{name}: no {golden.name} (run with --update)")
        elif golden.read_text() != log:
            problems.append(f"{name}: shot analysis differs from {golden.name}")
        problems += score(name, log)
    for p in problems:
        print("FAIL", p, file=sys.stderr)
    if not problems:
        print("shots ok")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
