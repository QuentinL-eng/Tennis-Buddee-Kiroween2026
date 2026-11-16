"""Shared input handling for the Kiro hook scripts (stdlib only: hooks may run under the system python3).

Kiro passes context to a command hook as JSON on stdin (IDE 1.x and CLI V3 write and close it; IDE 0.12 opened it and
never wrote, so a bare read hangs). Prompt hooks may get the prompt in USER_PROMPT instead. File hooks may get the
path as the {{filePath}} argument. These helpers read all three without ever blocking.
"""

from __future__ import annotations

import json
import os
import select
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
STATE = REPO / ".kiro" / "state"


def read_event(stream=None, timeout_s: float = 0.5) -> dict:
    """The hook's JSON event, or {} when stdin is a TTY, empty, never written, or not JSON."""
    stream = stream if stream is not None else sys.stdin
    try:
        if stream.isatty():
            return {}
        if hasattr(stream, "fileno"):
            try:
                ready, _, _ = select.select([stream], [], [], timeout_s)
            except (OSError, ValueError):
                ready = [stream]  # not a real file descriptor (tests): just read
            if not ready:
                return {}
        text = stream.read()
    except OSError:
        return {}
    try:
        data = json.loads(text) if text.strip() else {}
    except json.JSONDecodeError:
        return {}
    return data if isinstance(data, dict) else {}


def strings(value) -> list[str]:
    """Every string anywhere inside a JSON value."""
    if isinstance(value, str):
        return [value]
    if isinstance(value, dict):
        return [s for v in value.values() for s in strings(v)]
    if isinstance(value, list):
        return [s for v in value for s in strings(v)]
    return []


def repo_relative(path: str, repo: Path = REPO) -> str | None:
    """`path` (absolute or workspace-relative) as a repo-relative POSIX path, or None if it is outside the repo."""
    p = Path(path)
    p = p if p.is_absolute() else repo / p
    try:
        return p.resolve().relative_to(repo.resolve()).as_posix()
    except ValueError:
        return None


def file_arg(argv: list[str], event: dict) -> str | None:
    """The saved file: the {{filePath}} argument if Kiro substituted it, else a path field of the event."""
    for a in argv:
        if a and "{{" not in a:
            return a
    for key in ("file_path", "filePath", "path"):
        v = event.get(key) or (event.get("tool_input") or {}).get(key)
        if isinstance(v, str) and v:
            return v
    return None
