"""Tests for tools/skeleton_check.py (requirement F-1)."""

from pathlib import Path

from tools import skeleton_check as sc

STRUCTURE = """# x

```
core/        lib
apple/App    app
docs/adr/    adrs
runs/        ignored
```
"""


def make_repo(tmp_path: Path) -> Path:
    for name in ("core", "apple/App"):
        (tmp_path / name).mkdir(parents=True)
        (tmp_path / name / "README.md").write_text("# ok\n")
    (tmp_path / "docs/adr").mkdir(parents=True)
    (tmp_path / "docs/adr/0001-x.md").write_text("# 1\n")
    return tmp_path


def test_parses_folders():
    assert sc.folders_from_structure(STRUCTURE) == ["core", "apple/App", "docs/adr", "runs"]


def test_complete_repo_passes(tmp_path):
    assert sc.check(make_repo(tmp_path), STRUCTURE) == []


def test_missing_folder_fails(tmp_path):
    repo = make_repo(tmp_path)
    (repo / "core/README.md").unlink()
    (repo / "core").rmdir()
    assert sc.check(repo, STRUCTURE) == ["missing folder: core/"]


def test_missing_readme_fails(tmp_path):
    repo = make_repo(tmp_path)
    (repo / "apple/App/README.md").unlink()
    assert sc.check(repo, STRUCTURE) == ["missing README: apple/App/README.md"]


def test_long_readme_fails(tmp_path):
    repo = make_repo(tmp_path)
    (repo / "core/README.md").write_text("x\n" * 11)
    assert sc.check(repo, STRUCTURE) == ["README over 10 lines: core/README.md"]


def test_empty_adr_folder_fails(tmp_path):
    repo = make_repo(tmp_path)
    (repo / "docs/adr/0001-x.md").unlink()
    assert sc.check(repo, STRUCTURE) == ["docs/adr/ has no ADR"]


def test_real_repo_passes():
    assert sc.check(sc.REPO, sc.STRUCTURE.read_text()) == []
