"""Tip library and level word lists (CQ-3, CQ-4, CQ-6): good tips pass, every kind of bad tip is refused."""

from __future__ import annotations

import copy
import subprocess
import sys
from pathlib import Path

import pytest
import yaml

import gen_levels
import gen_tips

ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture(scope="module")
def world():
    config, tips = gen_tips.load()
    tools = yaml.safe_load((ROOT / "agent/tools.yaml").read_text())
    levels = yaml.safe_load((ROOT / "agent/levels.yaml").read_text())
    return config, tips, tools, levels


def broken(world, change):
    config, tips, tools, levels = world
    tip = copy.deepcopy(tips[0])
    change(tip)
    gen_tips.check(tip, tip["id"][4:] + ".yaml", config, tools, levels)


def test_tip_library_loads_with_twelve_tips(world):
    _, tips, _, _ = world
    assert len(tips) == 12
    assert [t["priority"] for t in tips] == sorted((t["priority"] for t in tips), reverse=True)


@pytest.mark.parametrize("name,change", [
    ("digit in cue", lambda t: t["cue"].update(new="Hit {along_cm} better in 5 tries.")),
    ("digit in fix", lambda t: t.update(fix="Do 10 reps.")),
    ("unknown placeholder", lambda t: t["cue"].update(new="Try {mystery} now.")),
    ("missing level", lambda t: t["cue"].pop("pro")),
    ("jargon at new level", lambda t: t["cue"].update(new="Hit the sweet spot, you are {along_cm} off.")),
    ("pro word at club level", lambda t: t["cue"].update(club="Use your kinetic chain, {along_cm} off.")),
    ("cues use different facts", lambda t: t["cue"].update(pro="Contact is off.")),
    ("unknown stroke", lambda t: t.update(strokes=["overhead"])),
    ("unknown drill focus", lambda t: t.update(drill_focus="power")),
    ("unknown stat", lambda t: t["when"].append({"stat": "mystery", "op": "<", "value": 1})),
    ("bad op", lambda t: t["when"].append({"stat": "shots", "op": "==", "value": 1})),
    ("no rule", lambda t: t.update(when=[])),
    ("half-signed review", lambda t: t.update(reviewed_by="Coach", reviewed_on=None)),
    ("bad provenance", lambda t: t.update(provenance="guessed")),
])
def test_bad_tips_are_refused(world, name, change):
    with pytest.raises(SystemExit):
        broken(world, change)


def test_every_cue_passes_its_own_levels_word_check(world):
    _, tips, _, levels = world
    for tip in tips:
        for level, cue in tip["cue"].items():
            for t in levels["terms"]:
                if gen_levels.ORDER.index(t["from"]) > gen_levels.ORDER.index(level):
                    assert not gen_tips.term_in(cue, t["term"]), (tip["id"], level, t["term"])


def test_plain_wordings_never_contain_a_term_of_their_own_or_higher_level():
    spec = gen_levels.load()
    for t in spec["terms"]:
        for other in spec["terms"]:
            assert not gen_tips.term_in(t["plain"], other["term"]), (t["term"], t["plain"], other["term"])


def test_bad_level_lists_are_refused(monkeypatch, tmp_path):
    good = yaml.safe_load((ROOT / "agent/levels.yaml").read_text())
    for change in (
        lambda s: s["terms"].append(dict(s["terms"][0])),  # duplicate term
        lambda s: s["terms"][0].update(plain="sweet spot again"),  # plain wording holds the term
        lambda s: s["terms"][0].update(plain="in 3 words"),  # digit
        lambda s: s["terms"][0].update(**{"from": "new"}),  # a term for everyone is not a term
        lambda s: s.update(default="expert"),
    ):
        spec = copy.deepcopy(good)
        change(spec)
        path = tmp_path / "levels.yaml"
        path.write_text(yaml.safe_dump(spec))
        monkeypatch.setattr(gen_levels, "SRC", path)
        with pytest.raises(SystemExit):
            gen_levels.load()


def test_release_builds_ship_only_signed_tips():
    """CQ-6: outside DEBUG the shipped list is filtered by reviewer; the generated code must say so."""
    swift = (ROOT / "agent/generated/swift/AgentTools/AgentTips.swift").read_text()
    assert "#if DEBUG\n        all\n        #else\n        all.filter { $0.reviewedBy != nil }\n        #endif" in swift


@pytest.mark.parametrize("script", ["gen_tools.py", "gen_levels.py", "gen_tips.py"])
def test_generated_files_are_fresh(script):
    r = subprocess.run([sys.executable, str(ROOT / "agent" / script), "--check"], capture_output=True, text=True)
    assert r.returncode == 0, r.stdout + r.stderr


def test_diagnose_vectors():
    import json

    from diagnose import diagnose

    cases = json.loads((ROOT / "agent/tips/vectors.json").read_text())["cases"]
    for c in cases:
        got = [t["id"] for t in diagnose(c["stroke"], c["stats"])]
        assert got == c["expect"], c["name"]


def test_every_tip_has_its_three_layers(world):
    _, tips, _, _ = world
    for t in tips:
        assert (t["kind"] == "issue") == bool(t.get("target")), t["id"]
        assert list(t["coached"]) == gen_tips.LEVELS
        assert all(list(t["coached"][lv]) == gen_tips.STEPS for lv in gen_tips.LEVELS)


@pytest.mark.parametrize("name,change", [
    ("issue tip without a target", lambda t: t.pop("target")),
    ("praise tip with a target", lambda t: t.update(kind="praise")),
    ("unknown target stat", lambda t: t["target"].update(stat="mystery")),
    ("target unit that does not match the stat", lambda t: t["target"].update(unit="rpm")),
    ("digit in a coached step", lambda t: t["coached"]["club"].update(change="Take 2 steps.")),
    ("number word in a coached step", lambda t: t["coached"]["new"].update(feel="It should feel like one motion.")),
    ("a missing step", lambda t: t["coached"]["pro"].pop("check")),
    ("a missing level of steps", lambda t: t["coached"].pop("new")),
    ("jargon in a new player's step", lambda t: t["coached"]["new"].update(change="Aim for the sweet spot.")),
    ("pro jargon in a club player's step", lambda t: t["coached"]["club"].update(feel="Feel the kinetic chain.")),
    ("unknown placeholder in a step", lambda t: t["coached"]["new"].update(check="Watch {mystery}.")),
    ("unknown metric", lambda t: t["measure"].update(metric="vibes")),
    ("target noun missing a level", lambda t: t["target"]["noun"].pop("pro")),
    ("unknown kind", lambda t: t.update(kind="nice")),
])
def test_bad_layers_are_refused(world, name, change):
    config, tips, tools, levels = world
    tip = copy.deepcopy(next(t for t in tips if t["id"] == "tip.hits_toward_tip"))
    change(tip)
    with pytest.raises(SystemExit):
        gen_tips.check(tip, "hits_toward_tip.yaml", config, tools, levels)
