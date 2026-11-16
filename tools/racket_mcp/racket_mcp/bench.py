"""Run the Bluetooth bench scripts (firmware/bench/*.py) as subprocesses.

`tools/` imports no package (structure.md), so the bench scripts, which import protocol/generated, run in their own
process from the repo root with the repo's `bench` dependency group.
"""

from __future__ import annotations

import json
import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
BENCH = ["uv", "run", "--frozen", "--group", "bench", "python"]


@dataclass
class Result:
    exit_code: int | None  # None: killed at the time limit
    output: str


def run(argv: list[str], timeout_s: float, cwd: Path = REPO) -> Result:
    try:
        p = subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=timeout_s)
        return Result(p.returncode, p.stdout + p.stderr)
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"") + (e.stderr or b"")
        return Result(None, out.decode(errors="replace") if isinstance(out, bytes) else out)


def bluetooth_problem(r: Result) -> str | None:
    """Name the Bluetooth failure, so the agent is not left with a bare timeout."""
    if r.exit_code is None and "connected to" not in r.output:
        return ("Bluetooth unavailable: the scan never returned. This process has no Bluetooth permission (the agent "
                "sandbox cannot use CoreBluetooth). Start racket-mcp from your own Terminal: see tools/racket_mcp/README.md.")
    if "racket not found" in r.output:
        return "Bluetooth: racket not found. Is it powered and advertising, and is no other client connected?"
    if "Bluetooth" in r.output and ("denied" in r.output.lower() or "unauthorized" in r.output.lower()):
        return "Bluetooth permission denied for this process: allow it in System Settings > Privacy > Bluetooth."
    return None


def capture_hits(seconds: float, runner=run) -> dict:
    with tempfile.TemporaryDirectory() as d:
        out = Path(d) / "hits.jsonl"
        r = runner(BENCH + ["firmware/bench/cli.py", "--seconds", str(seconds), "--json", str(out)],
                   timeout_s=seconds + 45)
        hits = []
        if out.is_file():
            for line in out.read_text().splitlines():
                h = json.loads(line)
                hits.append({"shot_id": f"{h['shot_id'] >> 16}.{h['shot_id'] & 0xFFFF}", "time": h["time"],
                             "detector": h["detector"], "window_samples": len(h["samples"])})
    problem = bluetooth_problem(r)
    return {"ok": r.exit_code == 0 and problem is None, "exit_code": r.exit_code, "problem": problem,
            "hits": hits, "output": r.output}


def run_exactly_once(swing_seconds: float, runner=run) -> dict:
    r = runner(BENCH + ["firmware/bench/exactly_once.py", "--swing-seconds", str(swing_seconds)],
               timeout_s=swing_seconds + 240)
    problem = bluetooth_problem(r)
    verdict = next((ln.strip() for ln in reversed(r.output.splitlines()) if ln.startswith(("PASS", "FAIL"))), None)
    return {"ok": r.exit_code == 0 and problem is None and bool(verdict and verdict.startswith("PASS")),
            "exit_code": r.exit_code, "problem": problem, "verdict": verdict, "output": r.output}
