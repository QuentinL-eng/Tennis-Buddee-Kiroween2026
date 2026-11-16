"""PostFileSave hook: run the tests of the module a saved file belongs to (KW-8).

    run_module_tests.py --only firmware {{filePath}}

`--only <prefix>` limits it to files under that repo folder (the hook's matcher is a regex on the path, which can
also match a folder of the same name deeper in the tree, e.g. firmware/components/core). Exit 0 with a one-line
summary on stdout when the tests pass or the file needs none; exit 1 with the failing output tail on stderr.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hookio  # noqa: E402
import modules  # noqa: E402

TAIL_LINES = 40


def run(cmd: str, repo: Path) -> tuple[int, str]:
    p = subprocess.run(cmd, shell=True, cwd=repo, capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def main(argv: list[str], stdin=None, repo: Path = hookio.REPO, runner=run) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("path", nargs="?", default="")
    args = ap.parse_args(argv)
    raw = hookio.file_arg([args.path], hookio.read_event(stdin))
    rel = hookio.repo_relative(raw, repo) if raw else None
    if rel is None or (args.only and not rel.startswith(args.only.rstrip("/") + "/") and rel != args.only):
        return 0
    cmds = modules.tests_for(rel)
    for cmd in cmds:
        code, out = runner(cmd, repo)
        if code != 0:
            tail = "\n".join(out.splitlines()[-TAIL_LINES:])
            print(f"{rel} saved: `{cmd}` FAILED (exit {code})\n{tail}", file=sys.stderr)
            return 1
    print(f"{rel} saved: {', '.join(f'`{c}`' for c in cmds) or 'no tests needed'} passed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
