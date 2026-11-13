"""Check the repo's Kiro configuration against the formats in Kiro's docs (kiro-workflow spec, KW-6, KW-15 to KW-17).

Checked: steering front matter and inclusion modes; every #[[file:...]] / #[[folder:...]] reference resolves (and, with
--tracked, is committed or staged, so the branch never points at a file it does not contain); every spec folder has
its three files. Later tasks add hooks, agents, MCP config and property marks.

    python3 tools/kiro/kiro_check.py [--tracked]
Exit 0 when clean; otherwise one line per problem and exit 1.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]

INCLUSION = {"always", "fileMatch", "manual", "auto"}
REF = re.compile(r"#\[\[(file|folder):([^\]:]+)(?::(\d+)(?:-(\d+))?)?\]\]")
# v1 triggers and which take no matcher (kiro.dev/docs/ide/whats-new-v1/hooks, read 2026-11-12)
HOOK_TRIGGERS = {"SessionStart", "Stop", "UserPromptSubmit", "PreTaskExec", "PostTaskExec", "PreToolUse",
                 "PostToolUse", "PostFileCreate", "PostFileSave", "PostFileDelete", "SessionEnd", "PreCompact",
                 "PostCompact"}
NO_MATCHER = {"SessionStart", "Stop", "PreTaskExec", "PostTaskExec", "SessionEnd", "PreCompact", "PostCompact"}
# agent profile fields and selectors (kiro.dev/docs/custom-agents/configuration-reference, read 2026-11-12)
AGENT_FIELDS = {"name", "description", "prompt", "model", "tools", "excludedTools", "includeMcpJson", "includePowers",
                "mcpServers", "resources", "permissions", "hooks", "welcomeMessage"}
LEGACY_AGENT_FIELDS = {"toolsSettings", "allowedTools", "toolAliases", "keyboardShortcut"}
TOOL_TAGS = {"read", "write", "shell", "web", "subagent", "spec", "@builtin", "@mcp", "@powers", "*", "knowledge"}
CAPABILITIES = {"fs_read", "fs_write", "shell", "web_fetch", "web_search", "mcp", "subagent", "skill", "power",
                "context", "diagnostics", "sandbox_network", "all", "builtin", "filesystem"}
SECRETISH = re.compile(r"auth|token|key|secret|password", re.IGNORECASE)
SCRIPT = re.compile(r"\b(tools/[\w/.-]+\.(?:py|sh))\b")
SPEC_FILES = ({"requirements.md", "design.md", "tasks.md"}, {"bugfix.md", "design.md", "tasks.md"})


@dataclass(frozen=True)
class Problem:
    where: str
    reason: str

    def __str__(self) -> str:
        return f"{self.where}: {self.reason}"


def front_matter(text: str) -> tuple[dict | None, str]:
    """(front matter dict or None, body). Front matter must start on the very first line."""
    if not text.startswith("---\n"):
        return None, text
    end = text.find("\n---", 4)
    if end < 0:
        return None, text
    data = yaml.safe_load(text[4:end]) or {}
    return (data if isinstance(data, dict) else None), text[end + 4:]


def check_steering_file(path: Path, rel: str) -> list[Problem]:
    meta, _ = front_matter(path.read_text())
    if meta is None:
        return [Problem(rel, "no YAML front matter on line 1 (Kiro then treats it as always, silently)")]
    mode = meta.get("inclusion", "always")
    out = []
    if mode not in INCLUSION:
        out.append(Problem(rel, f"inclusion {mode!r} is not one of {sorted(INCLUSION)}"))
    if mode == "fileMatch":
        pat = meta.get("fileMatchPattern")
        pats = pat if isinstance(pat, list) else [pat]
        if not pat or not all(isinstance(p, str) and p for p in pats):
            out.append(Problem(rel, "fileMatch needs fileMatchPattern: a string or a list of strings"))
    if mode == "auto":
        for key in ("name", "description"):
            if not meta.get(key):
                out.append(Problem(rel, f"auto inclusion needs {key}"))
    return out


def tracked_files(repo: Path) -> set[str] | None:
    """Paths in HEAD plus the index; None outside a git checkout."""
    try:
        out = subprocess.run(["git", "ls-files", "--cached"], cwd=repo, capture_output=True, text=True, check=True)
    except (OSError, subprocess.CalledProcessError):
        return None
    return set(out.stdout.splitlines())


def check_refs(path: Path, rel: str, repo: Path, tracked: set[str] | None) -> list[Problem]:
    out = []
    for line_no, line in enumerate(path.read_text().splitlines(), 1):
        for kind, target, start, end in REF.findall(line):
            where = f"{rel}:{line_no}"
            p = repo / target
            if kind == "folder":
                if not p.is_dir():
                    out.append(Problem(where, f"folder reference {target} does not exist"))
                continue
            if not p.is_file():
                out.append(Problem(where, f"file reference {target} does not exist"))
                continue
            if tracked is not None and target not in tracked:
                out.append(Problem(where, f"file reference {target} is not committed or staged"))
            if start:
                n = len(p.read_text().splitlines())
                lo, hi = int(start), int(end or start)
                if not 1 <= lo <= hi <= n:
                    out.append(Problem(where, f"line range {lo}-{hi} is outside {target} ({n} lines)"))
    return out


def check_hooks(repo: Path) -> list[Problem]:
    """Standalone hook files, v1 schema (docs: IDE 1.0 'What's new: Hooks' and the Hooks reference)."""
    out: list[Problem] = []
    root = repo / ".kiro" / "hooks"
    if not root.is_dir():
        return out
    for legacy in sorted(root.glob("*.kiro.hook")):
        out.append(Problem(str(legacy.relative_to(repo)), "IDE 0.x .kiro.hook format: IDE 1.x never runs it; "
                                                           "convert to .kiro/hooks/<name>.json (v1)"))
    names: dict[str, str] = {}
    for path in sorted(root.glob("*.json")):
        rel = str(path.relative_to(repo))
        try:
            doc = json.loads(path.read_text())
        except json.JSONDecodeError as e:
            out.append(Problem(rel, f"not JSON: {e}"))
            continue
        if doc.get("version") != "v1":
            out.append(Problem(rel, 'version must be "v1"'))
        hooks = doc.get("hooks")
        if not isinstance(hooks, list) or not hooks:
            out.append(Problem(rel, "hooks must be a non-empty array"))
            continue
        for i, h in enumerate(hooks):
            where = f"{rel}[{i}]"
            name = h.get("name")
            if not name:
                out.append(Problem(where, "name is required"))
            elif name in names:
                out.append(Problem(where, f"name {name!r} also used in {names[name]}"))
            else:
                names[name] = rel
            trig = h.get("trigger")
            if trig not in HOOK_TRIGGERS:
                out.append(Problem(where, f"trigger {trig!r} is not one of {sorted(HOOK_TRIGGERS)}"))
            if "matcher" in h:
                if trig in NO_MATCHER:
                    out.append(Problem(where, f"{trig} takes no matcher"))
                try:
                    re.compile(h["matcher"])
                except (re.error, TypeError) as e:
                    out.append(Problem(where, f"matcher is not a regex: {e}"))
            action = h.get("action") or {}
            kind = action.get("type")
            if kind not in ("command", "agent"):
                out.append(Problem(where, 'action.type must be "command" or "agent"'))
            elif not isinstance(action.get(kind if kind == "command" else "prompt"), str):
                out.append(Problem(where, f"a {kind} action needs action.{'command' if kind == 'command' else 'prompt'}"))
            if kind == "command":
                for script in SCRIPT.findall(action.get("command", "")):
                    if not (repo / script).is_file():
                        out.append(Problem(where, f"command runs {script}, which does not exist"))
            t = h.get("timeout")
            if t is not None and (not isinstance(t, int) or t < 0):
                out.append(Problem(where, "timeout must be a whole number of seconds >= 0"))
    return out


def check_agents(repo: Path) -> list[Problem]:
    """Custom agents, IDE 1.0 / CLI V3 format (docs: custom-agents/configuration-reference). JSON or Markdown with
    front matter; checked offline because `kiro-cli agent validate` needs a login."""
    out: list[Problem] = []
    root = repo / ".kiro" / "agents"
    for path in sorted(root.glob("*")) if root.is_dir() else []:
        rel = str(path.relative_to(repo))
        if path.suffix == ".md":
            meta, body = front_matter(path.read_text())
            if meta is None:
                out.append(Problem(rel, "Markdown agent needs YAML front matter"))
                continue
            if not body.strip() and not meta.get("prompt"):
                out.append(Problem(rel, "no system prompt (empty body and no prompt field)"))
        elif path.suffix == ".json":
            meta = json.loads(path.read_text())
        else:
            continue
        for key in sorted(set(meta) - AGENT_FIELDS):
            out.append(Problem(rel, f"unknown field {key!r}"
                                    + (" (CLI 2.x legacy: use permissions)" if key in LEGACY_AGENT_FIELDS else "")))
        if meta.get("name") and meta["name"] != path.stem:
            out.append(Problem(rel, f"name {meta['name']!r} differs from the file name"))
        if not meta.get("description"):
            out.append(Problem(rel, "description is missing"))
        for t in meta.get("tools", []):
            if not (t in TOOL_TAGS or t.startswith("@") or t.startswith("subagent/")):
                out.append(Problem(rel, f"tool selector {t!r} is not a tag, @server or @server/tool"))
        for i, rule in enumerate((meta.get("permissions") or {}).get("rules", [])):
            if rule.get("capability") not in CAPABILITIES:
                out.append(Problem(rel, f"permissions.rules[{i}].capability {rule.get('capability')!r} is unknown"))
            if rule.get("effect") not in ("allow", "ask", "deny"):
                out.append(Problem(rel, f"permissions.rules[{i}].effect must be allow, ask or deny"))
            if not isinstance(rule.get("match"), list) or not rule["match"]:
                out.append(Problem(rel, f"permissions.rules[{i}].match must be a non-empty list"))
        for res in meta.get("resources", []):
            if isinstance(res, str) and res.startswith("file://"):
                target = res[len("file://"):]
                hits = list(repo.glob(target)) if any(c in target for c in "*?[") else [repo / target]
                if not any(h.is_file() for h in hits):
                    out.append(Problem(rel, f"resource {res} matches no file"))
    return out


def check_mcp(repo: Path) -> list[Problem]:
    """Workspace MCP config (docs: mcp/configuration): every server has command or url; no literal secret (headers
    and env values that look like credentials must be ${VAR}); plain-http servers only on loopback (KW-14)."""
    path = repo / ".kiro" / "settings" / "mcp.json"
    if not path.is_file():
        return []
    rel, out = str(path.relative_to(repo)), []
    servers = json.loads(path.read_text()).get("mcpServers", {})
    for name, s in servers.items():
        where = f"{rel}:{name}"
        if bool(s.get("command")) == bool(s.get("url")):
            out.append(Problem(where, "needs exactly one of command (local) or url (remote)"))
        url = s.get("url", "")
        if url.startswith("http://") and not re.match(r"http://(127\.0\.0\.1|localhost|\[::1\])[:/]", url):
            out.append(Problem(where, "plain http is only allowed to a loopback address"))
        for field in ("headers", "env"):
            for k, v in (s.get(field) or {}).items():
                if isinstance(v, str) and SECRETISH.search(k) and not re.search(r"\$\{[A-Z0-9_]+\}", v):
                    out.append(Problem(where, f"{field}.{k} holds a literal value: use ${{VAR}}"))
    return out


def requirement_ids(repo: Path) -> set[str]:
    ids = set()
    for req in (repo / ".kiro" / "specs").glob("*/requirements.md"):
        ids |= set(re.findall(r"^\*\*([A-Z]+-\d+)\b", req.read_text(), flags=re.MULTILINE))
    return ids


def check_properties(repo: Path, need_tests: bool = False) -> list[Problem]:
    """KW-17: each '### Property N:' in a spec design names existing requirement IDs and a Test line. With need_tests,
    a Test naming a file must name one that exists ('not yet' is allowed and stays visible)."""
    ids, out = requirement_ids(repo), []
    for design in sorted((repo / ".kiro" / "specs").glob("*/design.md")):
        rel = str(design.relative_to(repo))
        blocks = re.split(r"^### (Property \d+:.*)$", design.read_text(), flags=re.MULTILINE)
        for title, body in zip(blocks[1::2], blocks[2::2]):
            where = f"{rel}: {title.split(':')[0]}"
            m = re.search(r"\*\*Validates: Requirements ([^*]+)\*\*", body)
            if not m:
                out.append(Problem(where, "needs a **Validates: Requirements X-n** line"))
            else:
                for rid in re.findall(r"[A-Z]+-\d+", m.group(1)):
                    if rid not in ids:
                        out.append(Problem(where, f"validates {rid}, which no requirements.md defines"))
            t = re.search(r"^Test: (.+)$", body, flags=re.MULTILINE)
            if not t:
                out.append(Problem(where, "needs a Test: line (a test, or 'not yet ...')"))
            elif need_tests:
                for path in re.findall(r"`([\w./-]+\.py)(?:::[\w]+)?`", t.group(1)):
                    if not (repo / path).is_file():
                        out.append(Problem(where, f"test file {path} does not exist"))
    return out


def check_specs(repo: Path) -> list[Problem]:
    out = []
    root = repo / ".kiro" / "specs"
    for spec in sorted(p for p in root.iterdir() if p.is_dir()) if root.is_dir() else []:
        have = {f.name for f in spec.iterdir() if f.suffix == ".md"}
        if not any(need <= have for need in SPEC_FILES):
            out.append(Problem(f".kiro/specs/{spec.name}", f"needs requirements.md (or bugfix.md), design.md, tasks.md; "
                                                           f"has {sorted(have)}"))
    return out


def check_repo(repo: Path = REPO, tracked: bool = False) -> list[Problem]:
    files = tracked_files(repo) if tracked else None
    out: list[Problem] = []
    steering = repo / ".kiro" / "steering"
    for path in sorted(steering.glob("**/*.md")):
        rel = str(path.relative_to(repo))
        out += check_steering_file(path, rel)
        out += check_refs(path, rel, repo, files)
    out += check_specs(repo)
    out += check_hooks(repo)
    out += check_agents(repo)
    out += check_mcp(repo)
    out += check_properties(repo, need_tests=True)  # every named property test exists (task 11 on)
    return out


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tracked", action="store_true", help="also require referenced files to be committed or staged")
    args = ap.parse_args(argv)
    problems = check_repo(REPO, tracked=args.tracked)
    for p in problems:
        print(p)
    if not problems:
        print("kiro config ok")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
