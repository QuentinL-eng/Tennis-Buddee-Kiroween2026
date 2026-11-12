"""Run every fixture through the C, Python and Swift replay runners and compare with fixtures/<name>.golden.txt
(requirements C-13, C-14). `--update` rewrites the goldens from the Python runner (review the diff first)."""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "python"))
import tb_replay  # noqa: E402

REPO = Path(__file__).resolve().parents[1]
FIXTURES = REPO / "fixtures"


def run_binary(exe: Path, fixture: Path) -> str:
    res = subprocess.run([str(exe), str(fixture)], capture_output=True, text=True, timeout=600)
    if res.returncode != 0:
        raise SystemExit(f"{exe.name} failed on {fixture.name}: {res.stderr.strip()}")
    return res.stdout


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--c", type=Path)
    ap.add_argument("--swift", type=Path)
    ap.add_argument("--update", action="store_true")
    args = ap.parse_args()
    fixtures = sorted(FIXTURES.glob("*.bin"))
    if not fixtures:
        print("no fixtures", file=sys.stderr)
        return 1
    failed = 0
    for fx in fixtures:
        golden = fx.with_suffix(".golden.txt")
        py = "".join(line + "\n" for line in tb_replay.replay(fx))
        if args.update:
            golden.write_text(py)
            print(f"wrote {golden.name} ({py.count(chr(10))} lines)")
            continue
        expect = golden.read_text() if golden.exists() else None
        results = {"python": py}
        if args.c:
            results["c"] = run_binary(args.c, fx)
        if args.swift:
            results["swift"] = run_binary(args.swift, fx)
        for lang, got in results.items():
            if got != expect:
                failed += 1
                print(f"FAIL {fx.stem} [{lang}]: output differs from {golden.name}", file=sys.stderr)
        if all(got == expect for got in results.values()):
            impacts = expect.count("\nimpact ") + expect.startswith("impact ")
            print(f"ok   {fx.stem}: {', '.join(results)} identical ({expect.count(chr(10))} lines, {impacts} impacts)")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
