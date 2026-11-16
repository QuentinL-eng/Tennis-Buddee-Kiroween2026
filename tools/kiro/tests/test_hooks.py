"""Tests for the hook scripts and hook files (kiro-workflow KW-6, KW-8, KW-10; Property 1)."""

import io
import json
from pathlib import Path

from hypothesis import given, settings, strategies as st

from tools.kiro import golden_guard as gg
from tools.kiro import hookio, kiro_check as kc, modules, run_module_tests as rmt


def event(**tool_input) -> io.StringIO:
    return io.StringIO(json.dumps({"hook_event_name": "PreToolUse", "tool_name": "fs_write", "tool_input": tool_input}))


def check(stdin, state, env=None) -> int:
    return gg.main(["check"], stdin=stdin, state=state, env=env or {})


# ---- golden guard -----------------------------------------------------------------------------------------------
def test_write_to_golden_blocked_with_reason_on_stderr(tmp_path, capsys):
    assert check(event(path="fixtures/indoor_fh_8.golden.txt", text="x"), tmp_path) == 2
    assert "update goldens" in capsys.readouterr().err


def test_other_writes_and_reads_pass(tmp_path):
    assert check(event(path="core/src/impact.c", text="mentions a.golden.txt in content\nline 2"), tmp_path) == 0
    assert check(event(command="cat fixtures/x.golden.txt"), tmp_path) == 0
    assert check(event(command="make golden"), tmp_path) == 0
    assert check(event(command="git checkout -- fixtures/x.golden.txt"), tmp_path) == 0  # the remedy stays allowed


def test_shell_writes_blocked(tmp_path):
    for cmd in ["make golden-update", "make shots-update", "build/replay/replay f > fixtures/f.golden.txt",
                "cp a fixtures/f.golden.txt", "sed -i '' s/a/b/ fixtures/f.shots.golden.txt"]:
        assert check(event(command=cmd), tmp_path) == 2, cmd


def test_intent_sets_then_any_other_prompt_clears(tmp_path):
    assert gg.main(["intent"], stdin=io.StringIO(""), state=tmp_path, env={"USER_PROMPT": "please Update Goldens now"}) == 0
    assert check(event(path="f.golden.txt"), tmp_path) == 0
    gg.main(["intent"], stdin=io.StringIO(json.dumps({"prompt": "fix the typo"})), state=tmp_path, env={})
    assert check(event(path="f.golden.txt"), tmp_path) == 2


def test_task_intent_never_clears(tmp_path):
    gg.main(["intent"], stdin=io.StringIO(""), state=tmp_path, env={"USER_PROMPT": "update goldens"})
    gg.main(["intent", "--set-only"], stdin=io.StringIO(json.dumps({"task": "11. add a test"})), state=tmp_path, env={})
    assert check(event(path="f.golden.txt"), tmp_path) == 0
    (tmp_path / "allow-goldens").unlink()
    gg.main(["intent", "--set-only"], stdin=io.StringIO(json.dumps({"task": "5. update goldens after X"})),
            state=tmp_path, env={})
    assert check(event(path="f.golden.txt"), tmp_path) == 0


def test_env_override(tmp_path):
    assert check(event(path="f.golden.txt"), tmp_path, env={"KIRO_ALLOW_GOLDEN": "1"}) == 0


def test_saved_backstop(tmp_path, capsys):
    assert gg.main(["saved", "fixtures/a.golden.txt"], stdin=io.StringIO(""), state=tmp_path, env={}) == 1
    assert "git checkout -- fixtures/a.golden.txt" in capsys.readouterr().err
    assert gg.main(["saved", "{{filePath}}"], stdin=io.StringIO(json.dumps({"file_path": "x.golden.txt"})),
                   state=tmp_path, env={}) == 1
    assert gg.main(["saved", "core/src/a.c"], stdin=io.StringIO(""), state=tmp_path, env={}) == 0


def test_empty_or_unwritten_stdin_never_hangs(tmp_path):
    assert check(io.StringIO(""), tmp_path) == 0
    assert check(io.StringIO("not json"), tmp_path) == 0


path_part = st.text(st.characters(whitelist_categories=("Ll", "Lu", "Nd"), whitelist_characters="_-"), min_size=1,
                    max_size=12)


@settings(max_examples=200, deadline=None)
@given(dirs=st.lists(path_part, max_size=4), stem=path_part, key=st.sampled_from(["path", "file_path", "filePath"]),
       shots=st.booleans())
def test_property_1_every_golden_write_without_intent_is_blocked(tmp_path_factory, dirs, stem, key, shots):
    """Property 1: for any write naming a path ending in .golden.txt, with no marker, check exits 2."""
    state = tmp_path_factory.mktemp("s")
    path = "/".join([*dirs, stem + (".shots" if shots else "") + ".golden.txt"])
    assert check(event(**{key: path, "text": "anything"}), state) == 2


# ---- module tests on save ------------------------------------------------------------------------------------
def test_module_map():
    assert modules.tests_for("firmware/components/sampling/sampling.c") == ["make firmware-test"]
    assert modules.tests_for("firmware/bench/cli.py")[0].endswith("firmware/bench/tests")
    assert modules.tests_for("core/bindings/python/tb_core/__init__.py") == ["make py-test"]
    assert modules.tests_for("docs/kiro/USAGE.md") == []
    assert modules.tests_for_all(["core/src/a.c", "core/src/b.c"]) == ["make core-test", "make golden"]


def test_save_runs_only_files_under_the_named_folder(tmp_path):
    ran = []
    def runner(cmd, repo):
        ran.append(cmd)
        return 0, "ok"
    assert rmt.main(["--only", "core", str(hookio.REPO / "firmware/components/core/CMakeLists.txt")], runner=runner) == 0
    assert ran == []
    assert rmt.main(["--only", "firmware", "firmware/components/link/link_sm.c"], runner=runner) == 0
    assert ran == ["make firmware-test"]


def test_save_failure_goes_to_stderr(capsys):
    assert rmt.main(["--only", "firmware", "firmware/main/main.c"], runner=lambda c, r: (2, "boom\nFAILED x")) == 1
    err = capsys.readouterr().err
    assert "FAILED" in err and "make firmware-test" in err


# ---- hook files ----------------------------------------------------------------------------------------------
def write_hook(tmp: Path, name: str, doc) -> None:
    p = tmp / ".kiro" / "hooks" / name
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(doc if isinstance(doc, str) else json.dumps(doc))


def test_hook_schema_problems(tmp_path):
    write_hook(tmp_path, "old.kiro.hook", "{}")
    write_hook(tmp_path, "a.json", {"version": "v1", "hooks": [
        {"name": "x", "trigger": "fileEdited", "action": {"type": "askAgent"}},
        {"name": "x", "trigger": "Stop", "matcher": "(", "action": {"type": "command", "command": "python3 tools/nope.py"},
         "timeout": -1},
    ]})
    r = [p.reason for p in kc.check_hooks(tmp_path)]
    assert any("never runs it" in x for x in r)
    assert any("'fileEdited'" in x for x in r)
    assert any("action.type" in x for x in r)
    assert any("also used" in x for x in r)
    assert any("takes no matcher" in x for x in r)
    assert any("not a regex" in x for x in r)
    assert any("tools/nope.py" in x for x in r)
    assert any("timeout" in x for x in r)


def test_repo_hooks_are_v1_and_complete():
    assert kc.check_hooks(kc.REPO) == []
    triggers = {h["trigger"] for f in (kc.REPO / ".kiro/hooks").glob("*.json") for h in json.loads(f.read_text())["hooks"]}
    assert {"PreToolUse", "UserPromptSubmit", "PostFileSave", "PostFileCreate"} <= triggers
