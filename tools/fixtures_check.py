"""Validate every fixture against its manifest (requirements F-5, F-6).

Rules:
- every data file in fixtures/ has a sibling <stem>.manifest.json;
- every manifest matches fixtures/manifest.schema.json;
- the manifest's data_file exists and its SHA-256 matches data_sha256.
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import jsonschema

REPO = Path(__file__).resolve().parent.parent
FIXTURES = REPO / "fixtures"
SCHEMA_NAME = "manifest.schema.json"
MANIFEST_SUFFIX = ".manifest.json"
# Files in fixtures/ that are not recordings. Golden outputs are checked by their own tests.
NOT_DATA = {"README.md", SCHEMA_NAME}
GOLDEN_SUFFIX = ".golden.txt"  # replay logs, checked by `make golden`


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1 << 16), b""):
            h.update(block)
    return h.hexdigest()


def check(fixtures: Path, schema: dict) -> list[str]:
    """Return a list of problems; empty means every fixture is valid."""
    problems = []
    validator = jsonschema.Draft202012Validator(schema)
    files = sorted(p for p in fixtures.rglob("*") if p.is_file())
    manifests = [p for p in files if p.name.endswith(MANIFEST_SUFFIX)]
    described = set()

    for m in manifests:
        rel = m.relative_to(fixtures)
        try:
            data = json.loads(m.read_text())
        except json.JSONDecodeError as e:
            problems.append(f"{rel}: invalid JSON ({e.msg})")
            continue
        errors = sorted(validator.iter_errors(data), key=lambda e: list(e.path))
        for e in errors:
            where = "/".join(str(x) for x in e.path) or "(root)"
            problems.append(f"{rel}: {where}: {e.message}")
        if errors:
            continue
        data_path = m.parent / data["data_file"]
        described.add(data_path)
        if not data_path.is_file():
            problems.append(f"{rel}: data file missing: {data['data_file']}")
        elif sha256(data_path) != data["data_sha256"]:
            problems.append(f"{rel}: sha256 mismatch for {data['data_file']}")

    for p in files:
        if p.name in NOT_DATA or p.name.endswith(MANIFEST_SUFFIX) or p.name.endswith(GOLDEN_SUFFIX):
            continue
        if p not in described:
            problems.append(f"{p.relative_to(fixtures)}: no manifest")
    return problems


def main() -> int:
    schema = json.loads((FIXTURES / SCHEMA_NAME).read_text())
    problems = check(FIXTURES, schema)
    for p in problems:
        print(p, file=sys.stderr)
    if problems:
        return 1
    print("fixtures ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
