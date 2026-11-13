"""Tests for tools/kiro/stop_hook.py on a throwaway repo with a bare remote (kiro-workflow KW-7, Property 2)."""

import io
import subprocess
from pathlib import Path

import pytest
from hypothesis import HealthCheck, given, settings, strategies as st

from tools.kiro import stop_hook as sh


def git(repo: Path, *args: str) -> str:
    return subprocess.run(["git", *args], cwd=repo, capture_output=True, text=True, check=True).stdout


def make_repo(tmp: Path, branch: str = "work") -> Path:
    remote, repo = tmp / "remote.git", tmp / "repo"
    subprocess.run(["git", "init", "-q", "--bare", str(remote)], check=True)
    repo.mkdir()
    git(repo, "init", "-q", "-b", branch)
    git(repo, "config", "user.email", "t@example.invalid")
    git(repo, "config", "user.name", "test")
    git(repo, "remote", "add", "origin", str(remote))
    (repo / "core").mkdir()
    (repo / "core" / "a.c").write_text("int a;\n")
    (repo / "README.md").write_text("x\n")
    git(repo, "add", ".")
    git(repo, "commit", "-q", "-m", "base")
    return repo


class Runner:
    def __init__(self, fail_on: str | None = None):
        self.ran: list[str] = []
        self.fail_on = fail_on

    def __call__(self, cmd: str, repo: Path):
        self.ran.append(cmd)
        return (1, "FAILED: test_x\n") if self.fail_on and self.fail_on in cmd else (0, "ok\n")


def run(repo: Path, runner: Runner) -> int:
    return sh.main([], repo=repo, runner=runner, state=repo / ".kiro" / "state", stdin=io.StringIO(""))


def remote_head(repo: Path, branch: str) -> str:
    return subprocess.run(["git", "--git-dir", str(repo.parent / "remote.git"), "rev-parse", "--verify", "-q", branch],
                          capture_output=True, text=True).stdout.strip()


def test_nothing_changed_does_nothing(tmp_path):
    repo, r = make_repo(tmp_path), Runner()
    assert run(repo, r) == 0 and r.ran == []


def test_staged_change_is_tested_committed_and_pushed(tmp_path, capsys):
    repo, r = make_repo(tmp_path), Runner()
    (repo / "core" / "a.c").write_text("int a = 1;\n")
    git(repo, "add", "core/a.c")
    (repo / ".kiro" / "state").mkdir(parents=True)
    (repo / ".kiro" / "state" / "commit-message").write_text("task 9: thing\n")
    assert run(repo, r) == 0
    assert r.ran == ["make core-test", "make golden"]
    assert git(repo, "log", "-1", "--format=%s").strip() == "task 9: thing"
    assert remote_head(repo, "work") == git(repo, "rev-parse", "HEAD").strip()
    assert not (repo / ".kiro" / "state" / "commit-message").exists()
    assert "pushed origin/work" in capsys.readouterr().out


def test_failing_test_blocks_commit(tmp_path, capsys):
    repo, r = make_repo(tmp_path), Runner(fail_on="core-test")
    base = git(repo, "rev-parse", "HEAD")
    (repo / "core" / "a.c").write_text("broken\n")
    git(repo, "add", "core/a.c")
    assert run(repo, r) == 1
    assert git(repo, "rev-parse", "HEAD") == base
    assert "nothing committed" in capsys.readouterr().err


def test_unstaged_work_is_never_committed(tmp_path):
    repo, r = make_repo(tmp_path), Runner()
    run(repo, r)  # first snapshot
    (repo / "core" / "a.c").write_text("edited this turn\n")
    base = git(repo, "rev-parse", "HEAD")
    assert run(repo, r) == 0
    assert r.ran == ["make core-test", "make golden"]  # tested ...
    assert git(repo, "rev-parse", "HEAD") == base     # ... but not committed: nothing was staged


def test_old_dirty_work_not_retested_every_turn(tmp_path):
    repo = make_repo(tmp_path)
    (repo / "core" / "a.c").write_text("long-standing uncommitted work\n")
    first = Runner()
    run(repo, first)  # first run: no snapshot, nothing staged -> nothing tested
    assert first.ran == []
    again = Runner()
    run(repo, again)  # unchanged since the last stop -> still nothing
    assert again.ran == []


def test_kiro_files_get_the_tracked_reference_check(tmp_path):
    repo, r = make_repo(tmp_path), Runner()
    (repo / ".kiro" / "steering").mkdir(parents=True)
    (repo / ".kiro" / "steering" / "x.md").write_text("---\ninclusion: manual\n---\n")
    git(repo, "add", ".kiro/steering/x.md")
    run(repo, r)
    assert any("--tracked" in c for c in r.ran)


branch_names = st.one_of(st.sampled_from(["main", "master"]),
                         st.from_regex(r"[a-z][a-z0-9-]{0,15}", fullmatch=True))


@pytest.mark.parametrize("branch", ["main", "master"])
def test_protected_branch_never_pushed(tmp_path, branch, capsys):
    repo, r = make_repo(tmp_path, branch), Runner()
    (repo / "core" / "a.c").write_text("x\n")
    git(repo, "add", "core/a.c")
    assert run(repo, r) == 1
    assert remote_head(repo, branch) == ""
    assert "not committing" in capsys.readouterr().err


@settings(max_examples=25, deadline=None, suppress_health_check=[HealthCheck.function_scoped_fixture])
@given(branch=branch_names)
def test_property_2_pushes_iff_branch_is_not_protected(tmp_path_factory, branch):
    """Property 2: for any branch, the hook pushes exactly when it is not main or master."""
    repo, r = make_repo(tmp_path_factory.mktemp("p"), branch), Runner()
    (repo / "core" / "a.c").write_text("y\n")
    git(repo, "add", "core/a.c")
    run(repo, r)
    pushed = remote_head(repo, branch) != ""
    assert pushed == (branch not in sh.PROTECTED)


def test_detached_head_never_pushed(tmp_path):
    repo, r = make_repo(tmp_path), Runner()
    git(repo, "checkout", "-q", "--detach")
    (repo / "core" / "a.c").write_text("z\n")
    git(repo, "add", "core/a.c")
    assert run(repo, r) == 1
