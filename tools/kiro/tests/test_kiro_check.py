"""Tests for tools/kiro/kiro_check.py (kiro-workflow KW-15, KW-16; Property 3)."""

from pathlib import Path

from hypothesis import given, settings, strategies as st

from tools.kiro import kiro_check as kc


def repo_with(tmp: Path, files: dict[str, str]) -> Path:
    for rel, text in files.items():
        p = tmp / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
    return tmp


def reasons(repo: Path) -> list[str]:
    return [p.reason for p in kc.check_repo(repo)]


def test_real_repo_is_clean():
    # the commit-time run adds --tracked (the stop hook and CI); here new files may still be unstaged
    assert [str(p) for p in kc.check_repo(kc.REPO)] == []


def test_split_steering_is_scoped():
    steer = kc.REPO / ".kiro" / "steering"
    modes = {p.stem: kc.front_matter(p.read_text())[0]["inclusion"] for p in steer.glob("*.md")}
    assert modes["firmware"] == modes["core"] == modes["protocol"] == "fileMatch"
    assert modes["hardware-facts"] == "manual"


def test_missing_front_matter_is_refused(tmp_path):
    repo = repo_with(tmp_path, {".kiro/steering/a.md": "# no front matter\n"})
    assert any("front matter" in r for r in reasons(repo))


def test_bad_inclusion_and_missing_pattern(tmp_path):
    repo = repo_with(tmp_path, {
        ".kiro/steering/a.md": "---\ninclusion: sometimes\n---\n",
        ".kiro/steering/b.md": "---\ninclusion: fileMatch\n---\n",
        ".kiro/steering/c.md": "---\ninclusion: auto\nname: c\n---\n",
    })
    r = reasons(repo)
    assert any("'sometimes'" in x for x in r)
    assert any("fileMatchPattern" in x for x in r)
    assert any("needs description" in x for x in r)


def test_pattern_list_accepted(tmp_path):
    repo = repo_with(tmp_path, {".kiro/steering/a.md": '---\ninclusion: fileMatch\nfileMatchPattern: ["x/**", "y/*"]\n---\n'})
    assert reasons(repo) == []


def test_reference_checks(tmp_path):
    repo = repo_with(tmp_path, {
        "src/f.txt": "one\ntwo\nthree\n",
        ".kiro/steering/a.md": "---\ninclusion: manual\n---\n#[[file:src/f.txt]] #[[file:src/f.txt:2-3]]\n"
                               "#[[file:src/missing.txt]] #[[file:src/f.txt:2-9]] #[[folder:src]] #[[folder:nope]]\n",
    })
    r = reasons(repo)
    assert any("src/missing.txt does not exist" in x for x in r)
    assert any("line range 2-9" in x for x in r)
    assert any("folder reference nope" in x for x in r)
    assert len(r) == 3


def test_mcp_config_rules(tmp_path):
    import json
    repo = repo_with(tmp_path, {".kiro/settings/mcp.json": json.dumps({"mcpServers": {
        "ok": {"url": "http://127.0.0.1:8765/mcp"},
        "remote-http": {"url": "http://example.com/mcp"},
        "leak": {"url": "https://x/mcp", "headers": {"Authorization": "Bearer ghp_abc"}},
        "both": {"url": "https://x", "command": "y"},
        "fine": {"url": "https://x", "headers": {"Authorization": "Bearer ${TOKEN}"}},
    }})})
    r = [str(p) for p in kc.check_mcp(repo)]
    assert len(r) == 3
    assert any("remote-http" in x and "loopback" in x for x in r)
    assert any("leak" in x and "literal" in x for x in r)
    assert any("both" in x for x in r)
    assert kc.check_mcp(kc.REPO) == []


def test_property_marks(tmp_path):
    repo = repo_with(tmp_path, {
        ".kiro/specs/s/requirements.md": "**S-1 A**\nWHEN x THE SYSTEM SHALL y.\n",
        ".kiro/specs/s/tasks.md": "",
        ".kiro/specs/s/design.md": "## Correctness properties\n"
            "### Property 1: ok\n*For any* x.\n**Validates: Requirements S-1**\nTest: `t/test_a.py::test_x`\n"
            "### Property 2: bad id\n**Validates: Requirements S-9**\nTest: not yet\n"
            "### Property 3: no marks\n*For any* y.\n",
    })
    r = [str(p) for p in kc.check_properties(repo)]
    assert any("Property 2" in x and "S-9" in x for x in r)
    assert sum("Property 3" in x for x in r) == 2
    assert not any("Property 1" in x for x in r)
    assert any("t/test_a.py does not exist" in str(x) for x in kc.check_properties(repo, need_tests=True))


def test_every_spec_marks_properties():
    designs = (kc.REPO / ".kiro" / "specs").glob("*/design.md")
    assert all("### Property 1:" in d.read_text() for d in designs)


def test_spec_needs_three_files(tmp_path):
    repo = repo_with(tmp_path, {".kiro/specs/s/requirements.md": "", ".kiro/specs/s/tasks.md": "",
                                ".kiro/specs/b/bugfix.md": "", ".kiro/specs/b/design.md": "", ".kiro/specs/b/tasks.md": ""})
    r = reasons(repo)
    assert len(r) == 1 and "design.md" in r[0]


@settings(max_examples=60, deadline=None)
@given(n_lines=st.integers(1, 30), lo=st.integers(0, 40), span=st.integers(0, 10))
def test_property_3_line_ranges_resolve_iff_inside(tmp_path_factory, n_lines, lo, span):
    """Property 3: a line reference is accepted exactly when the range is inside the file."""
    tmp = tmp_path_factory.mktemp("r")
    hi = lo + span
    repo = repo_with(tmp, {"f.txt": "x\n" * n_lines, ".kiro/steering/a.md": f"---\ninclusion: manual\n---\n#[[file:f.txt:{lo}-{hi}]]\n"})
    inside = 1 <= lo <= hi <= n_lines
    assert (reasons(repo) == []) == inside
