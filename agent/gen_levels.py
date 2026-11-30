"""Generate the player-level word lists from agent/levels.yaml (requirement CQ-3, one source).

    uv run --frozen python agent/gen_levels.py           # write generated files
    uv run --frozen python agent/gen_levels.py --check   # fail if they are stale
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "levels.yaml"
SWIFT = ROOT / "generated/swift/AgentTools/AgentLevels.swift"
PY = ROOT / "generated/python/tb_agent_levels.py"
ORDER = ["new", "club", "pro"]


def load() -> dict:
    spec = yaml.safe_load(SRC.read_text())
    if list(spec["levels"]) != ORDER:
        raise SystemExit(f"levels must be exactly {ORDER}, in that order")
    if spec["default"] not in ORDER:
        raise SystemExit("default must be one of the levels")
    seen = set()
    for t in spec["terms"]:
        term = t["term"]
        if term != term.lower() or term in seen:
            raise SystemExit(f"term must be unique and lower case: {term!r}")
        seen.add(term)
        if t["from"] not in ORDER[1:]:
            raise SystemExit(f"{term}: 'from' must be club or pro")
        if any(ch.isdigit() for ch in t["plain"] + term) or not t["plain"]:
            raise SystemExit(f"{term}: plain words must exist and hold no digits")
        if term in t["plain"].lower():
            raise SystemExit(f"{term}: the plain wording must not contain the term")
    return spec


def swift(spec: dict, sha: str) -> str:
    out = ["// GENERATED, DO NOT EDIT. Source: agent/levels.yaml", f"// levels.yaml sha256 {sha}",
           "// Regenerate with `make agent-tools`.", "",
           "/// How much tennis language a player wants to hear (CQ-1).",
           "public enum PlayerLevel: String, CaseIterable, Sendable, Comparable {"]
    out += [f"    case {name} = \"{name}\"" for name in ORDER]
    out += ["", "    public static let `default` = PlayerLevel." + spec["default"], "",
            "    public static func < (a: PlayerLevel, b: PlayerLevel) -> Bool {",
            "        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!", "    }", "",
            "    public var label: String {", "        switch self {"]
    out += [f"        case .{n}: {json.dumps(spec['levels'][n]['label'])}" for n in ORDER]
    out += ["        }", "    }", "", "    /// One line of the system prompt that sets the voice.", "    public var style: String {",
            "        switch self {"]
    out += [f"        case .{n}: {json.dumps(spec['levels'][n]['style'].strip())}" for n in ORDER]
    out += ["        }", "    }", "}", "", "public struct LevelTerm: Equatable, Sendable {",
            "    public let term: String", "    public let from: PlayerLevel", "    public let plain: String", "}", "",
            "public enum LevelTerms {", "    public static let all: [LevelTerm] = ["]
    for t in spec["terms"]:
        out.append(f"        LevelTerm(term: {json.dumps(t['term'])}, from: .{t['from']}, plain: {json.dumps(t['plain'])}),")
    out += ["    ]", "}", ""]
    return "\n".join(out)


def python(spec: dict, sha: str) -> str:
    terms = [{"term": t["term"], "from": t["from"], "plain": t["plain"]} for t in spec["terms"]]
    levels = {n: {"label": spec["levels"][n]["label"], "style": spec["levels"][n]["style"].strip()} for n in ORDER}
    return "\n".join([
        "# GENERATED, DO NOT EDIT. Source: agent/levels.yaml", f"# levels.yaml sha256 {sha}",
        "# Regenerate with `make agent-tools`.", "",
        f"ORDER = {ORDER!r}", f"DEFAULT = {spec['default']!r}", f"SOURCE_SHA256 = {sha!r}",
        f"LEVELS = {json.dumps(levels, indent=4)}", f"TERMS = {json.dumps(terms, indent=4)}", ""])


def main() -> int:
    sha = hashlib.sha256(SRC.read_bytes()).hexdigest()
    spec = load()
    files = {SWIFT: swift(spec, sha), PY: python(spec, sha)}
    if "--check" in sys.argv:
        stale = [p for p, text in files.items() if not p.exists() or p.read_text() != text]
        for p in stale:
            print(f"stale: {p.relative_to(ROOT.parent)} (run make agent-tools)")
        return 1 if stale else 0
    for p, text in files.items():
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
        print(f"wrote {p.relative_to(ROOT.parent)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
