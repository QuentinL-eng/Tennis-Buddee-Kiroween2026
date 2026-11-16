"""Offline checks of .kiro/agents (kiro-workflow KW-1 to KW-4); the CLI's own validate needs a login."""

from tools.kiro import kiro_check as kc

AGENTS = kc.REPO / ".kiro" / "agents"


def meta(name: str) -> dict:
    return kc.front_matter((AGENTS / f"{name}.md").read_text())[0]


def test_repo_agents_pass_the_offline_schema():
    assert kc.check_agents(kc.REPO) == []
    assert {p.stem for p in AGENTS.glob("*.md")} == {"firmware-reviewer", "fixture-curator", "eval-runner"}


def test_reviewers_cannot_write():
    for name in ("firmware-reviewer", "fixture-curator", "eval-runner"):
        m = meta(name)
        assert not {"write", "*", "@builtin"} & set(m["tools"]), name
        assert any(r["capability"] == "fs_write" and r["effect"] == "deny" for r in m["permissions"]["rules"]), name


def test_reviewer_shell_is_git_read_only():
    allowed = [p for r in meta("firmware-reviewer")["permissions"]["rules"] if r["capability"] == "shell"
               and r["effect"] == "allow" for p in r["match"]]
    assert all(p.split()[0] in ("git", "wc") for p in allowed)
    assert not any(w in p for p in allowed for w in ("commit", "push", "add", "reset", "checkout"))


def test_eval_runner_has_no_shell_and_refuses_scores():
    m = meta("eval-runner")
    assert m["tools"] == ["read"]
    body = kc.front_matter((AGENTS / "eval-runner.md").read_text())[1]
    assert "no score is reported" in body and "Never report" in body


def test_bad_agent_is_refused(tmp_path):
    d = tmp_path / ".kiro" / "agents"
    d.mkdir(parents=True)
    (d / "x.md").write_text("---\nname: y\ntools: [\"fs_read\"]\nallowedTools: [\"read\"]\n"
                            "permissions:\n  rules:\n    - {capability: disk, effect: maybe, match: []}\n"
                            "resources: [\"file://nope.md\"]\n---\nprompt\n")
    r = " | ".join(p.reason for p in kc.check_agents(tmp_path))
    for expect in ("differs from the file name", "description is missing", "'fs_read'", "CLI 2.x legacy",
                   "capability 'disk'", "allow, ask or deny", "non-empty list", "matches no file"):
        assert expect in r, expect
