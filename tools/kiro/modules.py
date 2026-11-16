"""Which tests prove a change to which files (shared by the Stop hook and the file-save hooks; KW-7, KW-8).

Each rule: a repo-relative path prefix -> make targets (or a shell command) that test that module. A path matches the
longest prefix. Files with no rule (docs, steering) need no test run.
"""

from __future__ import annotations

RULES: dict[str, list[str]] = {
    "core/bindings/python/": ["make py-test"],
    "core/": ["make core-test", "make golden"],
    "protocol/racket.proto.yaml": ["make protocol", "make protocol-check"],
    "protocol/": ["make protocol-check"],
    "firmware/host/pbt/": ["make pbt"],
    "firmware/bench/": ["uv run --frozen pytest -q firmware/bench/tests"],
    "firmware/": ["make firmware-test"],
    "replay/": ["make golden", "make shots"],
    "fixtures/": ["make fixtures-check", "make golden", "make shots"],
    "tools/racket_mcp/": ["uv run --frozen --directory tools/racket_mcp pytest -q"],
    "tools/kiro/": ["uv run --frozen pytest -q tools/kiro/tests", "uv run --frozen python tools/kiro/kiro_check.py"],
    "tools/": ["make tools-test"],
    ".kiro/": ["uv run --frozen python tools/kiro/kiro_check.py"],
    "ml/": ["make py-test"],
    "pyproject.toml": ["make tools-test"],
}


def tests_for(path: str) -> list[str]:
    best = max((p for p in RULES if path == p or path.startswith(p)), key=len, default=None)
    return RULES[best] if best else []


def tests_for_all(paths: list[str]) -> list[str]:
    """Union of the commands for `paths`, in first-seen order, each once."""
    out: list[str] = []
    for p in paths:
        for cmd in tests_for(p):
            if cmd not in out:
                out.append(cmd)
    return out
