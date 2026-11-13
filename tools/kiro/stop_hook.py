"""Stop hook: test what changed, then commit what is staged and push the branch (kiro-workflow KW-7, Property 2).

    python3 tools/kiro/stop_hook.py

1. Changed files = files staged now, plus working-tree files whose content changed since the previous Stop (a
   snapshot of content hashes in .kiro/state/stop-snapshot.json). Long-standing uncommitted work is not re-tested
   every turn; on the first run only staged files count.
2. Run the tests for those files (tools/kiro/modules.py). A failure: exit 1, failing output on stderr, no commit.
3. All passed and files are staged: commit them (message from .kiro/state/commit-message if present, which is then
   removed) and `git push origin <branch>`. The hook never stages anything itself, so only the files the agent
   chose for the task are committed. It never pushes main, master or a detached HEAD.
Nothing changed: exit 0 silently.
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hookio  # noqa: E402
import modules  # noqa: E402

PROTECTED = {"main", "master"}
TAIL_LINES = 40


def git(repo: Path, *args: str, check: bool = True) -> str:
    p = subprocess.run(["git", *args], cwd=repo, capture_output=True, text=True)
    if check and p.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)}: {p.stderr.strip()}")
    return p.stdout


def run_shell(cmd: str, repo: Path) -> tuple[int, str]:
    p = subprocess.run(cmd, shell=True, cwd=repo, capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def dirty_paths(repo: Path) -> list[str]:
    out = git(repo, "status", "--porcelain", "-z", "--untracked-files=all")
    paths, parts, i = [], out.split("\0"), 0
    while i < len(parts):
        entry = parts[i]
        if len(entry) > 3:
            paths.append(entry[3:])
            if entry[0] in "RC":  # rename/copy: the next field is the old path
                i += 1
        i += 1
    return paths


def staged_paths(repo: Path) -> list[str]:
    return [p for p in git(repo, "diff", "--cached", "--name-only", "-z").split("\0") if p]


def content_hashes(repo: Path, paths: list[str]) -> dict[str, str]:
    present = [p for p in paths if (repo / p).is_file()]
    hashes = git(repo, "hash-object", "--", *present).split() if present else []
    out = dict(zip(present, hashes))
    out.update({p: "deleted" for p in paths if p not in out})
    return out


def branch_to_push(repo: Path) -> str | None:
    name = git(repo, "symbolic-ref", "--quiet", "--short", "HEAD", check=False).strip()
    return name if name and name not in PROTECTED else None


def main(argv: list[str] | None = None, repo: Path = hookio.REPO, runner=run_shell, state: Path | None = None,
         stdin=None) -> int:
    state = state if state is not None else repo / ".kiro" / "state"
    hookio.read_event(stdin)  # drain the Stop event; nothing in it is needed
    snap_file = state / "stop-snapshot.json"
    previous = json.loads(snap_file.read_text()) if snap_file.is_file() else None
    dirty = [p for p in dirty_paths(repo) if not p.startswith(".kiro/state/")]  # the hook's own files
    now = content_hashes(repo, dirty)
    state.mkdir(parents=True, exist_ok=True)
    snap_file.write_text(json.dumps(now, indent=0, sort_keys=True))

    staged = staged_paths(repo)
    changed = [p for p in dirty if previous is not None and previous.get(p) != now[p]]
    to_test = list(dict.fromkeys(staged + changed))
    if not to_test:
        return 0
    cmds = modules.tests_for_all(to_test)
    if any(p.startswith(".kiro/") for p in staged):
        cmds.append("uv run --frozen python tools/kiro/kiro_check.py --tracked")
    for cmd in cmds:
        code, out = runner(cmd, repo)
        if code != 0:
            tail = "\n".join(out.splitlines()[-TAIL_LINES:])
            print(f"stop hook: `{cmd}` FAILED (exit {code}); nothing committed.\n{tail}", file=sys.stderr)
            return 1
    summary = f"stop hook: {len(cmds)} test command(s) passed for {len(to_test)} changed file(s)"
    if not staged:
        print(summary + "; nothing staged, nothing committed")
        return 0
    branch = branch_to_push(repo)
    if branch is None:
        print(summary + "; HEAD is main, master or detached: not committing or pushing", file=sys.stderr)
        return 1
    msg_file = state / "commit-message"
    message = msg_file.read_text().strip() if msg_file.is_file() else ""
    message = message or "kiro: " + ", ".join(staged[:5]) + (f" (+{len(staged) - 5})" if len(staged) > 5 else "")
    git(repo, "commit", "-q", "-m", message)
    msg_file.unlink(missing_ok=True)
    has_upstream = git(repo, "rev-parse", "--abbrev-ref", "@{upstream}", check=False).strip() != ""
    push = git(repo, "push", "-q", *([] if has_upstream else ["-u"]), "origin", branch, check=False)
    sha = git(repo, "rev-parse", "--short", "HEAD").strip()
    if git(repo, "rev-parse", f"origin/{branch}", check=False).strip()[:len(sha)] != sha:
        print(summary + f"; committed {sha} but push to origin/{branch} failed {push}", file=sys.stderr)
        return 1
    print(summary + f"; committed {sha} ({len(staged)} file(s)) and pushed origin/{branch}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
