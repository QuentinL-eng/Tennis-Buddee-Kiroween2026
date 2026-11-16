"""Counts for docs/kiro/USAGE.md (kiro-workflow task 13). Read-only over both repos.

Usage: python3 tools/kiro/compare_old_repo.py [path to the old repo]
The baseline in USAGE.md is a clone of github.com/QuentinL-eng/Tennis-Buddy-Smart-Racket; with no argument the
older local snapshot in Tennis-Buddee-reference/old-repo is counted.
"""
import re
import sys
from pathlib import Path

OLD = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.home() / "Projects/Hardware/Tennis-Buddee-reference/old-repo"
NEW = Path.home() / "Projects/Hardware/Tennis-Buddee"
EXT = {".swift", ".py", ".js", ".ts", ".tsx", ".cpp", ".c", ".h", ".html"}
SKIP = ("node_modules", ".venv", "/build/", ".pio", "/generated/", "_native.c", ".build", "__pycache__", "/runs/",
        "/Users/", "DerivedData", ".git/")


def files(root):
    for p in root.rglob("*"):
        s = "/" + str(p.relative_to(root))
        if p.is_file() and p.suffix in EXT and not any(k in s for k in SKIP):
            yield p


def is_test(p):
    s = str(p).lower()
    return "/test" in s or "tests/" in s or p.name.startswith("test_")


def grep(root, rx, tests=False):
    r = re.compile(rx, re.I)
    out = []
    for p in files(root):
        if is_test(p) != tests:
            continue
        try:
            if r.search(p.read_text(errors="ignore")):
                out.append(str(p.relative_to(root)))
        except OSError:
            pass
    return sorted(out)


if not OLD.is_dir():
    sys.exit(f"old repo not found: {OLD}")
for name, root in (("old", OLD), ("new", NEW)):
    src = [p for p in files(root) if not is_test(p)]
    big = [p for p in src if sum(1 for _ in p.open(errors="ignore")) > 300]
    tests = [p for p in files(root) if is_test(p) and p.suffix in {".py", ".c", ".swift", ".ts", ".js"}]
    print(f"== {name}")
    print("orientation filters:", grep(root, r"mahony|madgwick"))
    print("source files:", len(src), " over 300 lines:", len(big))
    print("test files:", len(tests))
    print("hypothesis property tests:", sum(p.read_text(errors="ignore").count("@given") +
                                            p.read_text(errors="ignore").count("RuleBasedStateMachine)")
                                            for p in tests if p.suffix == ".py"))
sys.exit(0)
