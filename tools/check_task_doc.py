"""Compare the racket's stack high-water marks with firmware/docs/tasks.md (firmware task 22, FW-33).

Usage:
    check_task_doc.py --port /dev/cu.usbmodemXXXX   ask a live racket (diag console `status`)
    check_task_doc.py --status-file capture.txt     check a saved `status` reply
    check_task_doc.py --self-test                    parser tests only (no racket)

Fails when a task in the table is missing from the reply or has less free stack than "Min free bytes".
"""

from __future__ import annotations

import argparse
import pathlib
import re
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOC = ROOT / "firmware" / "docs" / "tasks.md"


def read_table(text: str) -> dict[str, int]:
    """Task name -> required minimum free stack bytes, from the marked table."""
    m = re.search(r"<!-- task-table -->(.*?)<!-- /task-table -->", text, re.S)
    if not m:
        raise ValueError("tasks.md has no task-table markers")
    rows = [r.strip() for r in m.group(1).strip().splitlines() if r.strip().startswith("|")]
    header = [c.strip() for c in rows[0].strip("|").split("|")]
    name_col, min_col = header.index("Task"), header.index("Min free bytes")
    limits: dict[str, int] = {}
    for row in rows[2:]:  # skip header and |---| line
        cells = [c.strip() for c in row.strip("|").split("|")]
        limits[cells[name_col]] = int(cells[min_col])
    if not limits:
        raise ValueError("task table is empty")
    return limits


def read_status(text: str) -> dict[str, int | None]:
    """Task name -> free stack bytes (None = task not running), from a `status` reply."""
    m = re.search(r"stack free \(bytes\):(.*)", text)
    if not m:
        raise ValueError("status reply has no 'stack free' line")
    out: dict[str, int | None] = {}
    for name, value in re.findall(r"(\w+)=(\w+)", m.group(1)):
        out[name] = None if value == "none" else int(value)
    return out


def check(limits: dict[str, int], free: dict[str, int | None]) -> list[str]:
    problems = []
    for task, need in limits.items():
        have = free.get(task)
        if have is None:
            problems.append(f"{task}: not running (or not reported)")
        elif have < need:
            problems.append(f"{task}: {have} bytes free, table demands >= {need}")
    return problems


def ask_racket(port: str) -> str:
    import serial  # pyserial: only needed with a racket attached

    with serial.Serial(port, 115200, timeout=0.2) as s:
        s.reset_input_buffer()
        s.write(b"status\n")
        end, buf = time.time() + 2.0, b""
        while time.time() < end:
            buf += s.read(4096)
    return buf.decode(errors="replace")


def self_test() -> None:
    limits = read_table(DOC.read_text())
    assert {"sampling", "pipeline", "audio", "console", "main"} <= limits.keys(), limits
    ok = "stack free (bytes): sampling=2344 pipeline=3236 audio=3248 console=3000 main=1468\n"
    assert check(limits, read_status(ok)) == []
    low = ok.replace("sampling=2344", "sampling=100")
    assert any("sampling" in p for p in check(limits, read_status(low)))
    gone = ok.replace("audio=3248", "audio=none")
    assert any("audio: not running" in p for p in check(limits, read_status(gone)))
    missing = "stack free (bytes): sampling=2344\n"
    assert len(check(limits, read_status(missing))) == 4
    for bad in ("no status here", "<!-- task-table --><!-- /task-table -->"):
        try:
            (read_status if "status" in bad else read_table)(bad)
        except (ValueError, IndexError):
            continue
        raise AssertionError(f"accepted {bad!r}")
    print("check_task_doc self-test ok")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--port")
    g.add_argument("--status-file", type=pathlib.Path)
    g.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        self_test()
        return 0
    reply = ask_racket(a.port) if a.port else a.status_file.read_text()
    problems = check(read_table(DOC.read_text()), read_status(reply))
    for p in problems:
        print("FAIL", p)
    if not problems:
        print("task stacks ok:", reply[reply.find("stack free"):].splitlines()[0])
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
