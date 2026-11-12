"""Check that every folder listed in .kiro/steering/structure.md exists with a README.

The folder list is read from the first fenced code block of structure.md, so the
steering file stays the single source of truth for the layout (requirement F-1).
"""

from __future__ import annotations

import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
STRUCTURE = REPO / ".kiro" / "steering" / "structure.md"

# Folders that are gitignored by design; they must not need a README.
IGNORED = {"runs"}

MAX_README_LINES = 10


def folders_from_structure(text: str) -> list[str]:
    """Return the folder names from the first ``` block of structure.md."""
    lines = text.splitlines()
    start = lines.index("```") + 1
    end = lines.index("```", start)
    folders = []
    for line in lines[start:end]:
        if not line.strip():
            continue
        name = line.split()[0].rstrip("/")
        folders.append(name)
    return folders


def check(repo: Path, structure_text: str) -> list[str]:
    """Return a list of problems; empty means the skeleton is complete."""
    problems = []
    for name in folders_from_structure(structure_text):
        if name in IGNORED:
            continue
        readme = repo / name / "README.md"
        if not (repo / name).is_dir():
            problems.append(f"missing folder: {name}/")
        elif name == "docs/adr":
            # ADR folder holds decision records instead of a README.
            if not any((repo / name).glob("[0-9][0-9][0-9][0-9]-*.md")):
                problems.append("docs/adr/ has no ADR")
        elif not readme.is_file():
            problems.append(f"missing README: {name}/README.md")
        elif len(readme.read_text().splitlines()) > MAX_README_LINES:
            problems.append(f"README over {MAX_README_LINES} lines: {name}/README.md")
    return problems


def main() -> int:
    problems = check(REPO, STRUCTURE.read_text())
    for p in problems:
        print(p, file=sys.stderr)
    if problems:
        return 1
    print("skeleton ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
