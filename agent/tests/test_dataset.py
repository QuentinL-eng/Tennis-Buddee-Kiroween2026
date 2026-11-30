"""Training data and eval cases (CQ-9, CQ-10, CQ-12): clean, reproducible, split by player and by wording."""

from __future__ import annotations

import json
import re
from pathlib import Path

import pytest


import tb_agent_tips as tips_lib
from dataset import answers, build, golden, promptfmt
from numberwords import NUMBER_WORDS

ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture(scope="module")
def data():
    return build.build()


def test_number_words_match_the_apps_number_guard():
    swift = (ROOT / "apple/AgentKit/Sources/AgentKit/NumberGuard.swift").read_text()
    block = swift[swift.index("numberWords: Set<String> = ["):]
    block = block[: block.index("]")]
    assert set(re.findall(r'"([a-z]+)"', block)) == NUMBER_WORDS


def test_every_answer_passes_the_apps_guards(data):
    for split, d in data.items():
        assert d["rejected"] == 0, f"{split}: {d['rejected']} answers refused by the guards"


def test_examples_have_the_shape_the_trainer_needs(data):
    for d in data.values():
        for e in d["examples"]:
            assert e["prompt"].startswith(promptfmt.BOS) and e["prompt"].endswith("<|im_start|>assistant\n")
            assert e["completion"].endswith(promptfmt.END)
            if e["kind"] == "call":
                assert e["completion"].startswith(promptfmt.CALL_START) and "List of tools: [" in e["prompt"]
            else:
                assert "List of tools" not in e["prompt"] and promptfmt.CALL_START not in e["completion"]


def test_diagnose_answers_carry_the_vetted_cue_word_for_word(data):
    seen = 0
    for d in data.values():
        for e in d["examples"]:
            if e["kind"] == "answer" and e["tool"] == "diagnose" and e["tips"]:
                tip = next(t for t in tips_lib.TIPS if t["id"] == e["tips"][0])
                assert tip["cue"][e["level"]] in e["completion"]
                seen += 1
    assert seen > 100


def test_all_tools_and_levels_are_covered_in_every_split(data):
    for split, d in data.items():
        tools = {e["tool"] for e in d["examples"]}
        levels = {e["level"] for e in d["examples"]}
        assert tools == set(build.TOOL_WEIGHTS), split
        assert levels == set(build.LEVELS), split
        if split != "train":
            assert len(d["cases"]) >= 150, f"{split} has {len(d['cases'])} questions"


def test_splits_share_no_player_and_no_wording(data):
    players = {s: {c["profile"] for c in d["cases"]} for s, d in data.items()}
    assert not (players["train"] & players["dev"]) and not (players["train"] & players["test"]) and not (players["dev"] & players["test"])
    assert all(p.startswith("real-") or build.profile_split(p) == s for s, ps in players.items() for p in ps)
    # wording: the template behind every question belongs to exactly one split
    seen = {split: {c["template"] for c in d["cases"]} for split, d in data.items()}
    assert not (seen["train"] & seen["dev"]) and not (seen["train"] & seen["test"]) and not (seen["dev"] & seen["test"])


def test_the_real_player_is_only_ever_in_test(data):
    for split, d in data.items():
        reals = [c for c in d["cases"] if c["source"] == "real"]
        assert (len(reals) > 0) == (split == "test")


def test_build_is_reproducible_and_splits_json_is_current():
    assert build.main.__module__  # the CLI exists
    a, b = build.summary(build.build()), build.summary(build.build())
    assert a == b
    assert json.loads(build.SPLITS.read_text()) == a, "agent/dataset/splits.json is stale: run python -m dataset.build"


def test_golden_files_are_current():
    assert json.loads(golden.FILE.read_text()) == json.loads(json.dumps(golden.build()))
    assert json.loads(golden.PROMPTS_FILE.read_text()) == json.loads(json.dumps(golden.build_prompts()))


def test_answers_are_refused_when_they_break_a_guard():
    n, w = {"sweet_pct": "48%"}, {}
    assert answers.valid("You hit {sweet_pct}.", "club", n, w) == []
    assert "digit" in answers.valid("You hit 48%.", "club", n, w)
    assert "number word" in answers.valid("Try one more.", "club", n, w)
    assert any("unknown placeholder" in p for p in answers.valid("You hit {spin_rpm}.", "club", n, w))
    assert any("term above level" in p for p in answers.valid("Find the sweet spot.", "new", n, w))
    assert answers.valid("Find the sweet spot.", "club", n, w) == []


def test_prompt_format_matches_the_swift_unit_vector():
    """The vector in AgentKitTests.PromptTests.rendersLikeTheTemplate, rendered by the Python formatter."""
    out = promptfmt.BOS + "<|im_start|>system\nS\nList of tools: [{\"name\":\"a\"}, {\"name\":\"b\"}]<|im_end|>\n"
    out += "<|im_start|>user\nHi<|im_end|>\n<|im_start|>assistant\n"
    import tb_agent_tools as tools

    saved = tools.SCHEMAS
    try:
        tools.SCHEMAS = [{"name": "a"}, {"name": "b"}]
        assert promptfmt.render([("system", "S"), ("user", "Hi")], with_tools=True) == out
    finally:
        tools.SCHEMAS = saved


def test_measured_line_follows_the_floors_the_shots_minimum_and_the_two_biggest():
    from dataset import toolsim

    tip = next(t for t in tips_lib.TIPS if t["id"] == "tip.hits_toward_tip")
    gaps = [["swing_speed", -2.0], ["swing_path", 3.0], ["face_angle", 9.0], ["ball_spin", 600.0]]  # path is under its floor
    text, nums = toolsim.measured_line(tip, 80, gaps, "mph")
    assert "swing path" not in text and nums == {"gap1_by": "600 rpm", "gap2_by": "9\u00b0"}  # the two biggest, by size over floor
    assert toolsim.measured_line(tip, 29, gaps, "mph") == (None, {})
    assert toolsim.measured_line(tip, 80, None, "mph") == (None, {})
    text, nums = toolsim.measured_line(tip, 80, [["swing_speed", 0.5]], "mph")
    assert text.startswith("The racket data does not explain") and nums == {}
    late = next(t for t in tips_lib.TIPS if t["id"] == "tip.late_fade")  # no per-shot metric
    assert toolsim.measured_line(late, 80, gaps, "mph") == (None, {})


def test_progress_line_reads_direction_from_the_stat_and_never_guesses():
    from dataset import toolsim

    tip = next(t for t in tips_lib.TIPS if t["id"] == "tip.low_sweet_rate")  # higher is better, scale 10
    stats = {"sweet_pct": 40.0}
    word = lambda prev: toolsim.progress_line(tip, "club", stats, prev)[0].split("which is ")[1]
    assert word(20.0) == "better." and word(70.0) == "worse." and word(37.0) == "about the same."
    assert toolsim.progress_line(tip, "club", stats, None) == (None, {})
    assert toolsim.progress_line(tip, "club", stats, {"tip.other": 1.0}) == (None, {})
    assert toolsim.progress_line(tip, "club", stats, {"tip.low_sweet_rate": 20.0})[1] == {"prev_value": "20%", "now_value": "40%"}
