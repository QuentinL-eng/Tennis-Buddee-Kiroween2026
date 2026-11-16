"""Golden-file guard for Kiro hooks (kiro-workflow KW-10, Property 1).

Golden replay logs (`*.golden.txt`) are the cross-language contract: they change only when a task says so.

    golden_guard.py intent [--set-only]   UserPromptSubmit / PreTaskExec: "update goldens" in the prompt or task sets
                                          the marker; on a prompt without it the marker is cleared (--set-only never
                                          clears, so a task does not cancel the prompt's intent)
    golden_guard.py check                 PreToolUse (write, shell): exit 2 with the reason on stderr (Kiro blocks the
                                          call) when the call would change a golden file and there is no marker
    golden_guard.py saved <path>          PostFileSave on *.golden.txt: backstop for IDE builds that send an empty
                                          tool_input; exit 1 tells the agent to restore the file

The marker is `.kiro/state/allow-goldens` (gitignored), or the env var KIRO_ALLOW_GOLDEN=1.
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hookio  # noqa: E402

INTENT = re.compile(r"\bupdate[ -]goldens?\b", re.IGNORECASE)
GOLDEN_PATH = re.compile(r"\.golden\.txt\b")
UPDATE_TARGETS = re.compile(r"\b(golden-update|shots-update)\b|--update-golden")
# shell operations that write; restoring a golden from git (checkout/restore) is the remedy and stays allowed
SHELL_WRITES = re.compile(r"(?<![\d&])>>?(?!&)|\btee\b|\bcp\b|\bmv\b|\bsed\s+-i|\brm\b|\btruncate\b|\bdd\b|\bperl\s+-[a-z]*i")


def marker(state: Path) -> Path:
    return state / "allow-goldens"


def allowed(state: Path, env=os.environ) -> bool:
    return env.get("KIRO_ALLOW_GOLDEN") == "1" or marker(state).exists()


def would_change_golden(event: dict) -> str | None:
    """Why this tool call would change a golden file, or None."""
    tool_input = event.get("tool_input") or {}
    command = tool_input.get("command") if isinstance(tool_input, dict) else None
    if isinstance(command, str):
        if UPDATE_TARGETS.search(command):
            return f"shell command runs a golden update: {command[:120]}"
        if GOLDEN_PATH.search(command) and SHELL_WRITES.search(command):
            return f"shell command writes a golden file: {command[:120]}"
        return None
    for s in hookio.strings(tool_input):
        if GOLDEN_PATH.search(s) and len(s) < 4096 and "\n" not in s:  # a path, not file content
            return f"{event.get('tool_name', 'write tool')} targets {s}"
    return None


def reason_text(why: str) -> str:
    return (f"golden guard: {why}. Golden logs change only when the prompt or task says 'update goldens' "
            f"(then run make golden-update and review the diff).")


def main(argv: list[str], stdin=None, state: Path = hookio.STATE, env=os.environ) -> int:
    mode = argv[0] if argv else ""
    if mode == "intent":
        event = hookio.read_event(stdin)
        text = " ".join([env.get("USER_PROMPT", "")] + hookio.strings(event))
        if INTENT.search(text):
            state.mkdir(parents=True, exist_ok=True)
            marker(state).write_text("set by a prompt or task that said 'update goldens'\n")
        elif "--set-only" not in argv:
            marker(state).unlink(missing_ok=True)
        return 0
    if mode == "check":
        why = would_change_golden(hookio.read_event(stdin))
        if why and not allowed(state, env):
            print(reason_text(why), file=sys.stderr)
            return 2
        return 0
    if mode == "saved":
        path = hookio.file_arg(argv[1:], hookio.read_event(stdin))
        if path and GOLDEN_PATH.search(path) and not allowed(state, env):
            print(reason_text(f"{path} was changed") + f" Restore it: git checkout -- {path}", file=sys.stderr)
            return 1
        return 0
    print(__doc__, file=sys.stderr)
    return 64


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
