"""Firmware task 22: the task-table check (no racket needed)."""

import pathlib
import subprocess
import sys

import pytest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import check_task_doc as c  # noqa: E402

OK = "stack free (bytes): sampling=2344 pipeline=3236 audio=3248 console=3000 main=1468\n"


def test_doc_table_parses_with_every_task():
    limits = c.read_table(c.DOC.read_text())
    assert set(limits) == {"sampling", "pipeline", "audio", "console", "main"}
    assert all(v > 0 for v in limits.values())


def test_measured_capture_passes():
    assert c.check(c.read_table(c.DOC.read_text()), c.read_status(OK)) == []


@pytest.mark.parametrize(
    "reply, expect",
    [
        (OK.replace("sampling=2344", "sampling=100"), "sampling: 100 bytes free"),
        (OK.replace("audio=3248", "audio=none"), "audio: not running"),
        ("stack free (bytes): sampling=2344\n", "pipeline: not running"),
    ],
)
def test_short_or_missing_tasks_fail(reply, expect):
    problems = c.check(c.read_table(c.DOC.read_text()), c.read_status(reply))
    assert any(expect in p for p in problems), problems


def test_reply_without_stack_line_is_refused():
    with pytest.raises(ValueError):
        c.read_status("samples 10 gaps 0\n")


def test_status_file_mode(tmp_path):
    f = tmp_path / "status.txt"
    f.write_text(OK.replace("main=1468", "main=10"))
    r = subprocess.run([sys.executable, str(c.ROOT / "tools" / "check_task_doc.py"), "--status-file", str(f)],
                       capture_output=True, text=True)
    assert r.returncode == 1 and "main: 10 bytes free" in r.stdout
