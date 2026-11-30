"""What each coach tool returns, for the dataset generator.

This mirrors apple/App/Sources/Coach/CoachTools.swift (numbers formatted by code, words, code-written fallback) so
training chats show the model exactly the facts the app will give it. It is NOT a second analysis: the numbers come in
as a `lab` dict shaped like the app's StrokeLab. `agent/dataset/golden_tools.json` holds cases that both this module
and the app's CoachAppTests must reproduce, so the two cannot drift apart unseen.
"""

from __future__ import annotations

import json
import math
import re
from pathlib import Path

import tb_agent_levels as levels
import tb_agent_tips as tips_lib
from diagnose import diagnose

HERE = Path(__file__).resolve().parent
STROKE_NAMES = ["forehand", "backhand", "serve", "volley"]
SPIN_NAMES = ["topspin", "flat", "slice"]
MPS_TO_MPH = 2.2369362920544025


def rnd(x: float) -> int:
    """Swift's .rounded(): halves go away from zero."""
    return int(math.floor(abs(x) + 0.5)) * (1 if x >= 0 else -1)


def speed(ms: float, unit: str) -> str:
    v = ms * MPS_TO_MPH if unit == "mph" else ms * 3.6
    return f"{rnd(v)} {'mph' if unit == 'mph' else 'km/h'}"


def cm(m: float) -> str:
    return f"{rnd(abs(m) * 100)} cm"


def pct(f: float) -> str:
    return f"{rnd(f * 100)}%"


def rpm(v: float) -> str:
    return f"{rnd(v)} rpm"


def _result(numbers=None, words=None, fallback="", card="none", tips=None) -> dict:
    return {"numbers": numbers or {}, "words": words or {}, "fallback": fallback, "card": card, "tips": tips or []}


def none(what: str) -> dict:
    return _result(words={"note": "no shots yet"}, fallback=f"There are no {what} yet. Hit a few balls and ask again.")


def _what(stroke: str) -> str:
    return "shots" if stroke == "all" else stroke + "s"


def _along(m: float) -> str:
    return "toward the tip" if m >= 0 else "toward the throat"


def _across(m: float) -> str:
    return "left of center" if m >= 0 else "right of center"


def stroke_lab(lab: dict, stroke: str, unit: str) -> dict:
    if lab["shot_count"] <= 0:
        return none(_what(stroke))
    n = {"shots": str(lab["shot_count"])}
    w = {"stroke": "all strokes" if stroke == "all" else stroke}
    if lab.get("sweet_rate") is not None:
        n["sweet_pct"] = pct(lab["sweet_rate"])
    if lab.get("average_along") is not None:
        n["along_cm"] = cm(lab["average_along"])
        w["along_dir"] = _along(lab["average_along"])
    if lab.get("average_across") is not None:
        n["across_cm"] = cm(lab["average_across"])
        w["across_dir"] = _across(lab["average_across"])
    if lab.get("average_ball") is not None:
        n["ball_speed"] = speed(lab["average_ball"], unit)
    if lab.get("average_spin_rpm") is not None:
        n["spin_rpm"] = rpm(lab["average_spin_rpm"])
    if lab.get("most_spin"):
        w["top_spin_type"] = lab["most_spin"][0].lower()
    if lab.get("drop"):
        n["fade_pct"] = pct(lab["drop"][1])
        n["fade_after_shot"] = str(lab["drop"][0])
    else:
        w["fade"] = "swing speed holds up"
    title = "Your shots" if stroke == "all" else f"Your {stroke}"
    fb = f"{title}: {lab['shot_count']} shots"
    if lab.get("average_ball") is not None:
        fb += f", ball speed {speed(lab['average_ball'], unit)}"
    if lab.get("sweet_rate") is not None:
        fb += f", {pct(lab['sweet_rate'])} on the sweet spot"
    return _result(n, w, fb + ".", "stats")


def last_shot(shot: dict, unit: str) -> dict:
    stroke = STROKE_NAMES[shot["stroke"]] if shot["stroke"] < 4 else "shot"
    spin = SPIN_NAMES[shot["spin"]] if shot["spin"] < 3 else "unknown"
    along, across = _along(shot["along"]), _across(shot["across"])
    n = {"ball_speed": speed(shot["ball_speed"], unit), "along_cm": cm(shot["along"]), "across_cm": cm(shot["across"])}
    w = {"stroke": stroke, "spin_type": spin, "along_dir": along, "across_dir": across}
    fb = f"Last shot: {stroke}, {spin}, {n['ball_speed']}, {n['along_cm']} {along}."
    return _result(n, w, fb, "stats")


def compare(lab: dict, stroke: str, days: int, unit: str) -> dict:
    if lab["shot_count"] <= 0:
        return none(_what(stroke))
    n: dict[str, str] = {}
    w = {"period": "this week" if days == 7 else "this month"}
    if lab.get("average_ball") is not None:
        n["ball_speed"] = speed(lab["average_ball"], unit)
    c = lab.get("ball_change")
    if c is not None:
        n["ball_change"] = ("+" if c >= 0 else "-") + speed(abs(c), unit)
        b = lab.get("average_ball") or 0
        rel = c / b if b > 0 else 0
        w["direction"] = "better" if rel > 0.02 else "worse" if rel < -0.02 else "about the same"
    else:
        w["direction"] = "nothing to compare with yet"
    if lab.get("average_spin_rpm") is not None:
        n["spin_rpm"] = rpm(lab["average_spin_rpm"])
    if lab.get("spin_change_rpm") is not None:
        s = lab["spin_change_rpm"]
        n["spin_change"] = ("+" if s >= 0 else "-") + rpm(abs(s))
    if lab.get("sweet_rate") is not None:
        n["sweet_pct"] = pct(lab["sweet_rate"])
    title = ("This week" if days == 7 else "This month") + " vs before"
    fb = f"{title}: ball speed {n.get('ball_speed', '--')} ({n.get('ball_change', 'no change data')})."
    return _result(n, w, fb, "stats")


def session_summary(s: dict, unit: str) -> dict:
    minutes = rnd(s["seconds"] / 60)
    n = {"shots": str(s["shots"]), "minutes": f"{minutes} min"}
    w = {"title": s["title"]}
    if s.get("swing") is not None:
        n["swing_speed"] = speed(s["swing"], unit)
    if s.get("ball") is not None:
        n["ball_speed"] = speed(s["ball"], unit)
    if s.get("top_stroke"):
        w["top_stroke"] = s["top_stroke"]
    return _result(n, w, f"{s['title']}: {s['shots']} shots in {minutes} min.", "stats")


def diagnose_stats(lab: dict) -> dict[str, float]:
    s = {"shots": float(lab["shot_count"]), "fade_pct": (lab["drop"][1] if lab.get("drop") else 0) * 100}
    if lab.get("sweet_rate") is not None:
        s["sweet_pct"] = lab["sweet_rate"] * 100
    if lab.get("average_along") is not None:
        s["along_signed_cm"] = lab["average_along"] * 100
    if lab.get("average_across") is not None:
        s["across_abs_cm"] = abs(lab["average_across"]) * 100
    if lab.get("average_spin_rpm") is not None:
        s["spin_rpm"] = lab["average_spin_rpm"]
    if lab.get("flat_share") is not None:
        s["flat_pct"] = lab["flat_share"] * 100
    c, b = lab.get("ball_change"), lab.get("average_ball")
    if c is not None and b is not None and b - c > 0:
        s["ball_change_pct"] = c / (b - c) * 100
    if lab.get("ball_spread") is not None:
        s["spread_pct"] = lab["ball_spread"] * 100
    return s


def fill(cue: str, facts: dict[str, str]) -> str:
    out = cue
    for k, v in facts.items():
        out = out.replace("{" + k + "}", v)
    return out


def fmt_stat(stat: str, x: float) -> str:
    """A tip stat as the app shows it: cm and percent from the stat's unit (CoachTools.fmtStat)."""
    unit = tips_lib.STAT_UNIT[stat]
    return f"{rnd(abs(x))} cm" if unit == "cm" else f"{rnd(x)}%" if unit == "percent" else f"{rnd(x)} rpm"


def gap_by(quantity: str, delta: float, unit: str) -> str:
    if quantity == "swing_speed":
        return speed(abs(delta), unit)
    return f"{rnd(abs(delta))} rpm" if quantity == "ball_spin" else f"{rnd(abs(delta))}\u00b0"


def measured_line(tip: dict, shots: int, gaps: list | None, unit: str) -> tuple[str | None, dict[str, str]]:
    """CV-4, CV-5: what the racket measured between the best and worst shots, only above each quantity's noise floor."""
    m = tip.get("measure")
    cmp = tips_lib.COMPARE
    if not m or gaps is None or shots < cmp["min_shots"]:
        return None, {}
    order = list(cmp["quantities"])
    rows = [(q, d) for q, d in gaps if abs(d) >= cmp["quantities"][q]["floor"]]
    rows.sort(key=lambda r: (-abs(r[1]) / cmp["quantities"][r[0]]["floor"], order.index(r[0])))
    rows = rows[: cmp["max_reported"]]
    if not rows:
        return f"The racket data does not explain what changes between your {m['best']} and your {m['worst']}.", {}
    nums, parts = {}, []
    for k, (q, d) in enumerate(rows, 1):
        spec = cmp["quantities"][q]
        nums[f"gap{k}_by"] = gap_by(q, d, unit)
        parts.append(f"your {spec['label']} is {{gap{k}_by}} {spec['up'] if d > 0 else spec['down']}")
    return f"Your data shows: on your {m['best']}, " + " and ".join(parts) + f" than on your {m['worst']}.", nums


def progress_line(tip: dict, level: str, stats: dict, prev: "float | dict | None") -> tuple[str | None, dict[str, str]]:
    t = tip.get("target")
    if isinstance(prev, dict):  # a player's history: the tip's stat at the last check, per tip
        prev = prev.get(tip["id"])
    if prev is None or not t or t["stat"] not in stats:
        return None, {}
    stat, now, goal = t["stat"], stats[t["stat"]], t["goal"]
    better = tips_lib.STAT_BETTER[stat]
    gain = (abs(prev - goal) - abs(now - goal)) if better == "nearer" else (prev - now if better == "lower" else now - prev)
    word = "better" if gain > tips_lib.STAT_SCALE[stat] / 2 else "worse" if gain < -tips_lib.STAT_SCALE[stat] / 2 else "about the same"
    text = f"Since I last checked, {t['noun'][level]} went from {{prev_value}} to {{now_value}}, which is {word}."
    return text, {"prev_value": fmt_stat(stat, prev), "now_value": fmt_stat(stat, now)}


def diagnose_tool(lab: dict, stroke: str, level: str, unit: str, gaps: list | None = None, prev: float | None = None) -> dict:
    what = _what(stroke)
    if lab["shot_count"] <= 0:
        return none(what)
    if lab["shot_count"] < tips_lib.MIN_SHOTS:
        return _result(words={"note": "too few shots to see a pattern yet"},
                       fallback=f"I need at least {tips_lib.MIN_SHOTS} {what} to find a pattern, and you have "
                                f"{lab['shot_count']}. Keep hitting and ask again.")
    n = {"shots": str(lab["shot_count"])}
    w: dict[str, str] = {}
    if lab.get("sweet_rate") is not None:
        n["sweet_pct"] = pct(lab["sweet_rate"])
    if lab.get("average_along") is not None:
        n["along_cm"], w["along_dir"] = cm(lab["average_along"]), _along(lab["average_along"])
    if lab.get("average_across") is not None:
        n["across_cm"], w["across_dir"] = cm(lab["average_across"]), _across(lab["average_across"])
    if lab.get("average_spin_rpm") is not None:
        n["spin_rpm"] = rpm(lab["average_spin_rpm"])
    if lab.get("flat_share") is not None:
        n["flat_pct"] = pct(lab["flat_share"])
    if lab.get("drop"):
        n["fade_pct"], n["fade_after_shot"] = pct(lab["drop"][1]), str(lab["drop"][0])
    c, b = lab.get("ball_change"), lab.get("average_ball")
    if c is not None and b is not None and b - c > 0:
        n["ball_change"] = speed(abs(c), unit)
    if lab.get("ball_spread") is not None:
        n["spread_pct"] = pct(lab["ball_spread"])
    stats = diagnose_stats(lab)
    found = diagnose(stroke, stats)
    if not found:
        return _result(words={"note": "nothing stands out; offer a drill or more practice"},
                       fallback=f"Nothing stands out in your {what} right now. Keep hitting, or ask me for a drill.")
    tip = found[0]
    texts = {"advice": tip["cue"][level]}  # the main issue, then the exact change, what was measured, and the steps
    tg = tip.get("target")
    if tg and tg["stat"] in stats:
        texts["target"] = tg["cue"][level]
        n["target_change"] = fmt_stat(tg["stat"], stats[tg["stat"]] - tg["goal"])
        n["target_goal"] = fmt_stat(tg["stat"], tg["goal"])
    line, gap_nums = measured_line(tip, int(stats["shots"]), gaps, unit)
    if line:
        texts["measured"], n = line, {**n, **gap_nums}
    s = tip["coached"][level]
    texts["steps"] = f"Try this: {s['change']} {s['feel']} {s['check']}"
    line, prog = progress_line(tip, level, stats, prev)
    if line:
        texts["progress"], n = line, {**n, **prog}
    used = set(re.findall(r"\{([a-z_0-9]+)\}", " ".join(texts.values())))  # the model gets only the facts the texts use
    words = {**{k: v for k, v in w.items() if k in used}, **texts}
    numbers = {k: v for k, v in n.items() if k in used}
    order = ["advice", "target", "measured", "steps", "progress"]
    fb = " ".join(fill(texts[k], {**n, **w}) for k in order if k in texts)
    return _result(numbers, words, fb + " Tap Start drill to practise it.", "drill", [t["id"] for t in found])


_DRILLS = None


def make_drill(focus: str, stroke: str) -> dict:
    global _DRILLS
    if _DRILLS is None:
        _DRILLS = {(d["focus"], d["stroke"]): d for d in json.loads((HERE / "drills.json").read_text())}
    d = _DRILLS[(focus, stroke)]
    n = {"reps": str(d["reps"]), "sets": str(d["sets"]), "rest_s": f"{d['rest_s']} s", "target": d["target"]}
    fb = (f"Here is a drill for you: {d['title']}. {d['sets']} sets of {d['reps']} hits with {d['rest_s']} s rest. "
          "Tap Start drill when you're ready.")
    return _result(n, {"drill_title": d["title"]}, fb, "drill")


# facts the tip library already wrote for the level (CoachTools.levelTexts); they are not simplified again
LEVEL_TEXTS = {"advice", "target", "measured", "steps", "progress"}


def for_level(r: dict, level: str) -> dict:
    """CoachTools.forLevel: plain words, numbers' text and the fallback follow the player's level; advice stays."""
    return {**r, "words": {k: v if k in LEVEL_TEXTS else simplify(v, level) for k, v in r["words"].items()},
            "numbers": {k: simplify(v, level) for k, v in r["numbers"].items()}, "fallback": simplify(r["fallback"], level)}


def simplify(text: str, level: str) -> str:
    """The engine's fallback simplification (TermGuard.simplify) for text written by code."""
    order = levels.ORDER
    for t in sorted(levels.TERMS, key=lambda t: -len(t["term"])):
        if order.index(t["from"]) <= order.index(level):
            continue
        words = [re.escape(x) for x in re.split(r"[ -]", t["term"])]
        pat = re.compile(r"(?<![A-Za-z])" + r"[\s-]+".join(words) + r"s?(?![A-Za-z])", re.I)

        def swap(m, plain=t["plain"]):
            return plain[:1].upper() + plain[1:] if m.group(0)[:1].isupper() else plain

        text = pat.sub(swap, text)
    return text
