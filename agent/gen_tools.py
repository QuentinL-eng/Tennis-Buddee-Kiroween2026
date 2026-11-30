"""Generate the coach tool bindings from agent/tools.yaml (requirement CO-3, one schema source).

    uv run --frozen python agent/gen_tools.py           # write generated files
    uv run --frozen python agent/gen_tools.py --check   # fail if they are stale
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "tools.yaml"
SWIFT = ROOT / "generated/swift/AgentTools/AgentTools.swift"
PY = ROOT / "generated/python/tb_agent_tools.py"


def load() -> dict:
    spec = yaml.safe_load(SRC.read_text())
    enums = spec["enums"]
    names = set()
    for t in spec["tools"]:
        if t["name"] in names:
            raise SystemExit(f"duplicate tool {t['name']}")
        names.add(t["name"])
        for a in t["args"]:
            if a["type"] not in enums:
                raise SystemExit(f"{t['name']}.{a['name']}: unknown type {a['type']}")
        for f in t["facts"]:
            n = f["name"]
            if not n.replace("_", "").isalnum() or n != n.lower() or not f.get("about"):
                raise SystemExit(f"{t['name']}: bad fact {f}")
    return spec


def json_schema(tool: dict, enums: dict) -> dict:
    """The tool as the model sees it (canonical key order)."""
    props = {a["name"]: {"type": "string", "enum": enums[a["type"]], "description": a["description"]}
             for a in tool["args"]}
    return {"name": tool["name"], "description": tool["description"],
            "parameters": {"type": "object", "properties": props, "required": [a["name"] for a in tool["args"]]}}


def camel(s: str) -> str:
    p = s.split("_")
    return p[0] + "".join(w.title() for w in p[1:])


def pascal(s: str) -> str:
    return "".join(w.title() for w in s.split("_"))


def swift(spec: dict, sha: str) -> str:
    enums, m = spec["enums"], spec["model"]
    out = ["// GENERATED, DO NOT EDIT. Source: agent/tools.yaml", f"// tools.yaml sha256 {sha}",
           "// Regenerate with `make agent-tools`.", "", "public enum AgentTools {",
           f"    public static let version = {spec['version']}", f"    public static let sourceSHA256 = \"{sha}\""]
    schemas = [json_schema(t, enums) for t in spec["tools"]]
    js = json.dumps(schemas, separators=(",", ":"), ensure_ascii=True)
    out.append(f"    /// Every tool as JSON schema, the list the model is shown.")
    out.append(f"    public static let schemaJSON = {json.dumps(js)}")
    out.append("}")
    out.append("")
    out.append("/// The coach model file (ADR 0011).")
    out.append("public enum CoachModelPin {")
    for k in ("name", "repo", "file", "url", "sha256", "license"):
        out.append(f"    public static let {camel(k)} = {json.dumps(m[k])}")
    out.append(f"    public static let bytes: Int64 = {m['bytes']}")
    out.append(f"    public static let temperature: Float = {m['temperature']}")
    out.append(f"    public static let topK: Int32 = {m['top_k']}")
    out.append(f"    public static let repeatPenalty: Float = {m['repeat_penalty']}")
    out.append(f"    public static let context: UInt32 = {m['context']}")
    out.append("}")
    for name, values in enums.items():
        out += ["", f"public enum Tool{pascal(name)}: String, CaseIterable, Sendable {{"]
        out += [f"    case {camel(v)} = \"{v}\"" for v in values]
        out.append("}")
    out += ["", "/// A tool call the model asked for, with its arguments checked against the schema.",
            "public enum ToolCall: Equatable, Sendable {"]
    for t in spec["tools"]:
        args = ", ".join(f"{camel(a['name'])}: Tool{pascal(a['type'])}" for a in t["args"])
        out.append(f"    case {camel(t['name'])}{'(' + args + ')' if args else ''}")
    out += ["", "    public var name: String {", "        switch self {"]
    for t in spec["tools"]:
        out.append(f"        case .{camel(t['name'])}: \"{t['name']}\"")
    out += ["        }", "    }", "",
            "    /// The placeholders this tool's result offers the model.",
            "    public var facts: [String] {", "        switch self {"]
    for t in spec["tools"]:
        out.append(f"        case .{camel(t['name'])}: {json.dumps([f['name'] for f in t['facts']])}")
    out += ["        }", "    }", "",
            "    /// What each fact means, as the model is told.",
            "    public var factAbout: [String: String] {", "        switch self {"]
    for t in spec["tools"]:
        out.append(f"        case .{camel(t['name'])}: {json.dumps({f['name']: f['about'] for f in t['facts']})}"
                   .replace('{"', '["').replace('"}', '"]'))
    out += ["        }", "    }", "",
            "    /// Builds a call from a name and string arguments; nil when the name or any argument is not in the schema.",
            "    public init?(name: String, arguments: [String: String]) {", "        switch name {"]
    for t in spec["tools"]:
        out.append(f"        case \"{t['name']}\":")
        if not t["args"]:
            out.append(f"            self = .{camel(t['name'])}")
            continue
        for a in t["args"]:
            out.append(f"            guard let {camel(a['name'])} = arguments[\"{a['name']}\"].flatMap(Tool{pascal(a['type'])}.init(rawValue:))"
                       " else { return nil }")
        args = ", ".join(f"{camel(a['name'])}: {camel(a['name'])}" for a in t["args"])
        out.append(f"            self = .{camel(t['name'])}({args})")
    out += ["        default:", "            return nil", "        }", "    }", "}", ""]
    return "\n".join(out)


def python(spec: dict, sha: str) -> str:
    schemas = [json_schema(t, spec["enums"]) for t in spec["tools"]]
    return "\n".join([
        "# GENERATED, DO NOT EDIT. Source: agent/tools.yaml", f"# tools.yaml sha256 {sha}",
        "# Regenerate with `make agent-tools`.", "",
        f"VERSION = {spec['version']}", f"SOURCE_SHA256 = {sha!r}",
        f"SCHEMAS = {json.dumps(schemas, indent=4)}",
        f"FACTS = {json.dumps({t['name']: {f['name']: f['about'] for f in t['facts']} for t in spec['tools']}, indent=4)}",
        f"MODEL = {json.dumps(spec['model'], indent=4)}", ""])


def main() -> int:
    raw = SRC.read_bytes()
    sha = hashlib.sha256(raw).hexdigest()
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
