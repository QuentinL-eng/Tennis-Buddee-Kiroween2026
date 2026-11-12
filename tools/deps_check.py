"""Check source imports against the dependency rules (requirement F-10).

Allowed package edges come from the table in .kiro/steering/structure.md.
Module names and restricted headers come from tools/deps_rules.yaml.
Covers C/C++ (#include), Swift (import), Python (import/from) and TS/JS (import/require).
"""

from __future__ import annotations

import ast
import re
import sys
from dataclasses import dataclass
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parent.parent
STRUCTURE = REPO / ".kiro" / "steering" / "structure.md"
RULES = REPO / "tools" / "deps_rules.yaml"

C_EXT = {".c", ".h", ".cpp", ".hpp", ".cc"}
SWIFT_EXT = {".swift"}
PY_EXT = {".py"}
TS_EXT = {".ts", ".tsx", ".js", ".mjs", ".cjs"}
SKIP_DIRS = {".git", ".build", "build", ".pio", "node_modules", ".venv", "__pycache__", "runs",
             "memory", "knowledge", ".kiro"}

C_INCLUDE = re.compile(r'^\s*#\s*include\s*([<"])([^>"]+)[>"]', re.M)
C_COMMENT_OR_STRING = re.compile(r'/\*.*?\*/|//[^\n]*|"(?:\\.|[^"\\\n])*"', re.S)
SWIFT_IMPORT = re.compile(
    r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|protocol|typealias|func|var|let)\s+)?(\w+)", re.M)
TS_IMPORT = re.compile(
    r"""(?:\bfrom\s*|\bimport\s*\(?\s*|\brequire\s*\(\s*)['"]([^'"]+)['"]""")


@dataclass(frozen=True)
class Violation:
    file: str
    line: int
    target: str
    reason: str

    def __str__(self) -> str:
        return f"{self.file}:{self.line}: {self.target}: {self.reason}"


def parse_structure(text: str) -> dict[str, set[str]]:
    """Return {package: allowed packages} from the dependency table in structure.md."""
    rules: dict[str, set[str]] = {}
    in_table = False
    for line in text.splitlines():
        if line.startswith("| Package | May depend on"):
            in_table = True
            continue
        if in_table:
            if not line.startswith("|"):
                break
            cells = [c.strip() for c in line.strip("|").split("|")]
            if set(cells[0]) <= {"-", " "}:
                continue
            pkgs = re.findall(r"`([^`]+)`", cells[0])
            allowed = set() if cells[1] == "none" else set(re.findall(r"`([^`]+)`", cells[1]))
            for p in pkgs:
                rules[p] = allowed
    if not rules:
        raise ValueError("dependency table not found in structure.md")
    return rules


class Checker:
    def __init__(self, allowed: dict[str, set[str]], rules: dict):
        self.allowed = allowed
        self.packages = sorted(allowed, key=len, reverse=True)  # longest prefix wins
        self.core_headers = set(rules["core_system_headers"])
        self.restricted = rules["restricted_includes"]
        self.tokens = rules.get("forbidden_tokens", [])
        self.by_kind: dict[str, dict[str, str]] = {}
        for pkg, ex in rules["exports"].items():
            if pkg not in allowed:
                raise ValueError(f"deps_rules.yaml names unknown package {pkg!r}")
            for kind, names in ex.items():
                for n in names:
                    self.by_kind.setdefault(kind, {})[n] = pkg

    def package_of(self, rel: str) -> str | None:
        for p in self.packages:
            if rel == p or rel.startswith(p + "/"):
                return p
        return None

    def _edge(self, src_pkg: str, dst_pkg: str | None) -> str | None:
        if dst_pkg is None or dst_pkg == src_pkg or dst_pkg in self.allowed[src_pkg]:
            return None
        return f"{src_pkg} may not depend on {dst_pkg} (structure.md)"

    def _module(self, kind: str, name: str) -> str | None:
        table = self.by_kind.get(kind, {})
        for mod, pkg in table.items():
            if mod.endswith("/"):  # C include prefix such as "rk/"
                if name.startswith(mod):
                    return pkg
            elif name == mod or name.startswith(mod + "/") or name.startswith(mod + "."):
                return pkg
        return None

    def _relative(self, src: Path, target: str, repo: Path) -> str | None:
        p = (src.parent / target).resolve()
        try:
            return self.package_of(p.relative_to(repo.resolve()).as_posix())
        except ValueError:
            return "(outside repo)"

    def check_file(self, path: Path, repo: Path) -> list[Violation]:
        rel = path.relative_to(repo).as_posix()
        pkg = self.package_of(rel)
        if pkg is None:
            return []
        text = path.read_text(errors="replace")
        out: list[Violation] = []

        def add(lineno: int, target: str, reason: str | None) -> None:
            if reason:
                out.append(Violation(rel, lineno, target, reason))

        def line_of(pos: int) -> int:
            return text.count("\n", 0, pos) + 1

        ext = path.suffix
        if ext in C_EXT:
            code = C_COMMENT_OR_STRING.sub(lambda m: re.sub(r"[^\n]", " ", m.group(0)), text)
            for rule in self.tokens:
                if any(rel.startswith(p) for p in rule["in"]) and not any(rel.startswith(e) for e in rule["except"]):
                    for m in re.finditer(rf"\b{re.escape(rule['token'])}\b", code):
                        add(line_of(m.start()), rule["token"], rule["reason"])
            for m in C_INCLUDE.finditer(text):
                kind, target = m.groups()
                n = line_of(m.start())
                dst = self._module("c_include_prefixes", target)
                if dst is None and kind == '"' and (path.parent / target).exists():
                    dst = self._relative(path, target, repo)
                if dst == "(outside repo)":
                    add(n, target, "include escapes the repo")
                    continue
                add(n, target, self._edge(pkg, dst))
                is_core_lib = rel.startswith(("core/src/", "core/include/"))
                if is_core_lib and dst is None and target not in self.core_headers:
                    add(n, target, "core may include only libc headers (deps_rules.yaml)")
                for r in self.restricted:
                    if any(target.startswith(p) for p in r["prefixes"]) and \
                            not any(rel.startswith(o) for o in r["only_in"]):
                        add(n, target, r["reason"])
        elif ext in SWIFT_EXT:
            for m in SWIFT_IMPORT.finditer(text):
                add(line_of(m.start()), m.group(1), self._edge(pkg, self._module("swift_modules", m.group(1))))
        elif ext in PY_EXT:
            try:
                tree = ast.parse(text)
            except SyntaxError as e:
                return [Violation(rel, e.lineno or 0, "", f"syntax error: {e.msg}")]
            for node in ast.walk(tree):
                names = []
                if isinstance(node, ast.Import):
                    names = [a.name for a in node.names]
                elif isinstance(node, ast.ImportFrom) and node.level == 0 and node.module:
                    names = [node.module]
                for name in names:
                    add(node.lineno, name, self._edge(pkg, self._module("python_modules", name)))
        elif ext in TS_EXT:
            for m in TS_IMPORT.finditer(text):
                target = m.group(1)
                if target.startswith("."):
                    dst = self._relative(path, target, repo)
                    if dst == "(outside repo)":
                        add(line_of(m.start()), target, "import escapes the repo")
                        continue
                else:
                    dst = self._module("ts_modules", target)
                add(line_of(m.start()), target, self._edge(pkg, dst))
        return out


def source_files(repo: Path):
    exts = C_EXT | SWIFT_EXT | PY_EXT | TS_EXT
    for p in sorted(repo.rglob("*")):
        if p.is_file() and p.suffix in exts and not (set(p.relative_to(repo).parts) & SKIP_DIRS):
            yield p


def load_checker(structure_text: str | None = None) -> Checker:
    text = structure_text if structure_text is not None else STRUCTURE.read_text()
    return Checker(parse_structure(text), yaml.safe_load(RULES.read_text()))


def main(argv: list[str]) -> int:
    checker = load_checker()
    files = [Path(a).resolve() for a in argv] if argv else list(source_files(REPO))
    violations = [v for f in files for v in checker.check_file(f, REPO)]
    for v in violations:
        print(v, file=sys.stderr)
    if violations:
        return 1
    print(f"deps ok ({len(files)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
