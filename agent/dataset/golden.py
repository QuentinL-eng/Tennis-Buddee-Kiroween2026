"""Golden cases for the tool simulator: inputs here, expected output written to golden_tools.json.

    uv run --frozen python -m dataset.golden --write

Python's pytest checks the committed file is what toolsim makes; the app's CoachAppTests run the same inputs through
CoachTools (Swift) and must get the same numbers, words and fallback text. That is how the two stay in step.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from dataset import toolsim as t

FILE = Path(__file__).resolve().parent / "golden_tools.json"


def lab(**kw) -> dict:
    base = {"shot_count": 40, "sweet_rate": 0.6, "average_along": 0.002, "average_across": 0.002, "average_ball": 20.0,
            "average_spin_rpm": 1500.0, "most_spin": ["Topspin", 0.6], "flat_share": 0.4, "ball_spread": 0.1,
            "ball_change": None, "spin_change_rpm": None, "drop": None}
    base.update(kw)
    return base


CASES = [
    {"name": "stroke lab forehand", "tool": "stroke_lab", "stroke": "forehand", "unit": "mph", "level": "club",
     "lab": lab(shot_count=318, sweet_rate=0.48, average_along=0.04, average_across=0.02, average_ball=22.8,
                average_spin_rpm=1600.0, most_spin=["Flat", 0.5], drop=[60, 0.08])},
    {"name": "stroke lab all in km/h, no fade, half rounds up", "tool": "stroke_lab", "stroke": "all", "unit": "kmh",
     "level": "club", "lab": lab(shot_count=90, sweet_rate=None, average_along=-0.025, average_across=-0.0125)},
    {"name": "stroke lab, new level swaps words", "tool": "stroke_lab", "stroke": "backhand", "unit": "mph", "level": "new",
     "lab": lab(shot_count=60, most_spin=["Topspin", 0.55])},
    {"name": "last shot, new level swaps words", "tool": "last_shot", "unit": "kmh", "level": "new",
     "shot": {"stroke": 1, "spin": 0, "ball_speed": 17.5, "along": -0.021, "across": 0.004}},
    {"name": "stroke lab empty", "tool": "stroke_lab", "stroke": "backhand", "unit": "mph", "level": "club",
     "lab": lab(shot_count=0)},
    {"name": "compare month, better", "tool": "compare_periods", "stroke": "backhand", "days": 30, "unit": "mph",
     "level": "club", "lab": lab(average_ball=21.0, ball_change=1.2, average_spin_rpm=1500.0, spin_change_rpm=-90.0,
                                 sweet_rate=0.55)},
    {"name": "compare week, worse", "tool": "compare_periods", "stroke": "serve", "days": 7, "unit": "kmh",
     "level": "club", "lab": lab(average_ball=30.0, ball_change=-1.5, spin_change_rpm=40.0)},
    {"name": "compare, nothing to compare with", "tool": "compare_periods", "stroke": "all", "days": 30, "unit": "mph",
     "level": "club", "lab": lab(ball_change=None)},
    {"name": "last shot", "tool": "last_shot", "unit": "mph", "level": "club",
     "shot": {"stroke": 0, "spin": 1, "ball_speed": 19.0, "along": 0.035, "across": -0.012}},
    {"name": "session summary", "tool": "session_summary", "unit": "mph", "level": "club",
     "session": {"title": "Evening practice", "shots": 64, "seconds": 2310.0, "swing": 14.7, "ball": 20.1,
                 "top_stroke": "forehand"}},
    {"name": "session summary, thin data, km/h", "tool": "session_summary", "unit": "kmh", "level": "new",
     "session": {"title": "Quick hit", "shots": 3, "seconds": 90.0, "swing": None, "ball": None, "top_stroke": None}},
    {"name": "diagnose tip side, new", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "new",
     "lab": lab(average_along=0.03)},
    {"name": "diagnose tip side, club", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "club",
     "lab": lab(average_along=0.03)},
    {"name": "diagnose tip side, pro", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "pro",
     "lab": lab(average_along=0.03)},
    {"name": "diagnose fade", "tool": "diagnose", "stroke": "all", "unit": "mph", "level": "club",
     "lab": lab(drop=[60, 0.08])},
    {"name": "diagnose low spin", "tool": "diagnose", "stroke": "backhand", "unit": "kmh", "level": "new",
     "lab": lab(average_spin_rpm=700.0)},
    {"name": "diagnose slower ball", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "pro",
     "lab": lab(ball_change=-2.0)},
    {"name": "diagnose with measured gaps and progress, club", "tool": "diagnose", "stroke": "forehand", "unit": "mph",
     "level": "club", "lab": lab(average_along=0.03, shot_count=80),
     "gaps": [["swing_speed", -2.0], ["swing_path", 3.0], ["face_angle", 5.5], ["ball_spin", 100.0]], "prev": 4.5},
    {"name": "diagnose gaps all under their floors, new", "tool": "diagnose", "stroke": "forehand", "unit": "kmh",
     "level": "new", "lab": lab(average_along=-0.03, shot_count=45),
     "gaps": [["swing_speed", 0.4], ["swing_path", -1.0], ["face_angle", 2.0], ["ball_spin", 50.0]], "prev": None},
    {"name": "diagnose gaps need 30 shots", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "club",
     "lab": lab(average_along=0.03, shot_count=25), "gaps": None, "prev": 3.0},
    {"name": "diagnose progress worse, pro, spin gap only", "tool": "diagnose", "stroke": "backhand", "unit": "mph",
     "level": "pro", "lab": lab(average_spin_rpm=700.0, shot_count=60), "gaps": [["swing_path", -6.0], ["swing_speed", 0.2]],
     "prev": 900.0},
    {"name": "diagnose progress about the same, new", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "new",
     "lab": lab(sweet_rate=0.4, shot_count=50), "gaps": None, "prev": 39.0},
    {"name": "diagnose praise tip has no target", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "club",
     "lab": lab(sweet_rate=0.85, shot_count=50), "gaps": None, "prev": None},
    {"name": "diagnose too few shots", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "club",
     "lab": lab(shot_count=5, average_along=0.05)},
    {"name": "diagnose nothing stands out", "tool": "diagnose", "stroke": "forehand", "unit": "mph", "level": "club",
     "lab": lab()},
    {"name": "diagnose serve", "tool": "diagnose", "stroke": "serve", "unit": "mph", "level": "new",
     "lab": lab(sweet_rate=0.4)},
]


def run(case: dict) -> dict:
    tool, unit, level = case["tool"], case["unit"], case["level"]
    if tool == "stroke_lab":
        r = t.stroke_lab(case["lab"], case["stroke"], unit)
    elif tool == "compare_periods":
        r = t.compare(case["lab"], case["stroke"], case["days"], unit)
    elif tool == "last_shot":
        r = t.last_shot(case["shot"], unit)
    elif tool == "session_summary":
        r = t.session_summary(case["session"], unit)
    else:
        r = t.diagnose_tool(case["lab"], case["stroke"], level, unit, case.get("gaps"), case.get("prev"))
    r = t.for_level(r, level)
    return {k: r[k] for k in ("numbers", "words", "fallback", "tips")}


def build() -> dict:
    return {"note": "Written by agent/dataset/golden.py. The app's CoachAppTests must reproduce every expect.",
            "cases": [{**c, "expect": run(c)} for c in CASES]}


PROMPTS_FILE = FILE.with_name("golden_prompts.json")
# (name, level, question, history, tool, args, the golden tool case it takes its facts from)
PROMPT_CASES = [
    ("stroke lab, new", "new", "How is my forehand?", [], "stroke_lab", {"stroke": "forehand"}, "stroke lab forehand"),
    ("diagnose, club, with history", "club", "What should I work on?",
     [["user", "How is my forehand?"], ["assistant", "Your forehand looks steady."]], "diagnose", {"stroke": "forehand"},
     "diagnose with measured gaps and progress, club"),
    ("drill, pro", "pro", "Make me a sweet spot drill for my forehand.", [], "make_drill",
     {"focus": "sweet_spot", "stroke": "forehand"}, None),
    ("last shot, club", "club", "How was my last shot?", [], "last_shot", {}, "last shot"),
    ("compare, new", "new", "Am I getting better this month?", [], "compare_periods", {"stroke": "all", "period": "month"},
     "compare, nothing to compare with"),
]


def build_prompts() -> dict:
    from dataset import promptfmt as p

    by_name = {c["name"]: c for c in CASES}
    cases = []
    for name, level, question, history, tool, args, source in PROMPT_CASES:
        if source:
            r = run(by_name[source])
            numbers, words = r["numbers"], r["words"]
        else:
            d = t.for_level(t.make_drill(args["focus"], args["stroke"]), level)
            numbers, words = d["numbers"], d["words"]
        hist = [tuple(h) for h in history]
        cases.append({"name": name, "level": level, "question": question, "history": history, "call": {"name": tool, "args": args},
                      "numbers": numbers, "words": words, "pass1": p.pass1(level, question, hist),
                      "pass2": p.pass2(level, question, tool, args, numbers, words, hist)})
    return {"note": "Written by agent/dataset/golden.py. AgentKitTests replay these through CoachEngine.", "cases": cases}


def write() -> None:
    FILE.write_text(json.dumps(build(), indent=2, sort_keys=True) + "\n")
    PROMPTS_FILE.write_text(json.dumps(build_prompts(), indent=2, sort_keys=True) + "\n")
    print(f"wrote {FILE.name} and {PROMPTS_FILE.name}")


if __name__ == "__main__":
    if "--write" in sys.argv:
        write()
    else:
        sys.exit("usage: python -m dataset.golden --write")
