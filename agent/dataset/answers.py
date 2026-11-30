"""The answer the coach should give for each tool result, at each level (requirements CQ-2, CQ-4, CQ-8, CQ-9).

Answers are written from templates, not by a model: every sentence uses only facts the tool result holds, numbers appear
only as `{placeholders}`, and `valid()` refuses anything the app's two guards would refuse (digits and number words,
unknown placeholders, words above the player's level). For `diagnose` the answer carries the vetted tip cue word for word,
so the model learns to pass advice on, not to invent it.
"""

from __future__ import annotations

import random
import re

import tb_agent_levels as levels
from numberwords import NUMBER_WORDS

HOLDER = re.compile(r"\{([a-z_0-9]+)\}")
ASK_NEXT = ["Ask me what to work on to get better.", "Ask me what to work on next.", "Ask me for tips on what to fix first."]
KEEP_GOING = ["Keep hitting and ask me again soon.", "Keep playing and ask again after your next session."]


def plural(stroke: str) -> str:
    return "shots" if stroke in ("all strokes", "shot") else stroke + "s"


def stroke_lab(rng: random.Random, level: str, n: dict, w: dict) -> str:
    if w.get("note") == "no shots yet":
        return "There are no shots yet. Hit a few balls and ask again."
    stroke = w.get("stroke", "shot")
    parts = []
    if "shots" in n:
        parts.append(rng.choice({
            "new": ["You have hit {shots} " + plural(stroke) + " so far.", "I looked at {shots} " + plural(stroke) + "."],
            "club": [("Across all your strokes" if stroke == "all strokes" else "Your " + stroke) + ": {shots} shots.",
                     "That is {shots} " + plural(stroke) + " in the last month."],
            "pro": ["{shots} " + plural(stroke) + " in the last month.", "Sample: {shots} " + plural(stroke) + "."],
        }[level]))
    extras = []
    if "sweet_pct" in n:
        extras.append({"new": "About {sweet_pct} of them hit the middle of the strings.", "club": "{sweet_pct} of them hit the sweet spot.",
                       "pro": "Sweet-spot rate is {sweet_pct}."}[level])
    if "along_cm" in n and "along_dir" in w:
        extras.append(rng.choice(["On average you hit {along_cm} {along_dir}.", "Your hits average {along_cm} {along_dir}."])
                      if level != "pro" else "Mean contact is {along_cm} {along_dir}.")
    if "ball_speed" in n:
        extras.append({"new": "The ball leaves at about {ball_speed} on average.", "club": "Average ball speed is {ball_speed}.",
                       "pro": "Mean ball speed {ball_speed}."}[level])
    if "spin_rpm" in n:
        extras.append("Average spin is {spin_rpm}.")
    if "fade_pct" in n:
        extras.append("Your swing slows by {fade_pct} after shot {fade_after_shot}.")
    elif w.get("fade"):
        extras.append("Your swing speed holds up through a session.")
    rng.shuffle(extras)
    parts += extras[:2]
    return " ".join(parts + [rng.choice(ASK_NEXT)])


def last_shot(rng: random.Random, level: str, n: dict, w: dict) -> str:
    first = {"new": "That was a {spin_type} {stroke} and the ball left at {ball_speed}.",
             "club": "That {stroke} was {spin_type} and left at {ball_speed}.",
             "pro": "{ball_speed}, {spin_type} {stroke}."}[level]
    first = first.replace("{spin_type}", w["spin_type"]).replace("{stroke}", w["stroke"])
    return " ".join([first, "It hit {along_cm} {along_dir} and {across_cm} {across_dir}.",
                     rng.choice(["Try to meet the next hit nearer the middle of the strings.", "Aim your next hit at the middle of the strings."]
                                if level == "new" else ["Try to meet the next hit nearer the middle.", "Aim your next hit at the middle of the racket."])])


def session_summary(rng: random.Random, level: str, n: dict, w: dict) -> str:
    if w.get("note") == "no shots yet":
        return "There are no sessions yet. Hit a few balls and ask again."
    title = w["title"]  # a plain word fact: the model copies it, so the answer does too
    parts = [title + ": {shots} shots in {minutes}."] if level != "pro" else [title + ", {shots} shots, {minutes}."]
    if "swing_speed" in n and "ball_speed" in n:
        parts.append("Your swing averaged {swing_speed} and the ball {ball_speed}.")
    elif "ball_speed" in n:
        parts.append("The ball averaged {ball_speed}.")
    if "top_stroke" in w:
        parts.append(f"You hit {w['top_stroke']}s the most.")
    return " ".join(parts + [rng.choice(ASK_NEXT)])


def compare(rng: random.Random, level: str, n: dict, w: dict) -> str:
    if w.get("note") == "no shots yet":
        return "There are no shots yet to compare. Hit a few balls and ask again."
    first = "Looking at " + w["period"] + ", your ball speed is {ball_speed}."
    d = w.get("direction")
    if d == "nothing to compare with yet" or "ball_change" not in n:
        return first + " " + "There is nothing to compare with yet. " + rng.choice(KEEP_GOING)
    second = {"better": "That is better than before, a change of {ball_change}.", "worse": "That is worse than before, a change of {ball_change}.",
              "about the same": "That is about the same as before, a change of {ball_change}."}[d]
    parts = [first, second]
    if "sweet_pct" in n and rng.random() < 0.5:
        parts.append({"new": "{sweet_pct} of your hits are in the middle of the strings.", "club": "{sweet_pct} of your hits are on the sweet spot.",
                      "pro": "Sweet-spot rate is {sweet_pct}."}[level])
    parts.append("Keep doing what you are doing." if d == "better" else rng.choice(ASK_NEXT))
    return " ".join(parts)


def make_drill(rng: random.Random, level: str, n: dict, w: dict) -> str:
    first = rng.choice(["Here is a drill: " + w["drill_title"] + ".", "Try this drill: " + w["drill_title"] + "."])
    return " ".join([first, "Do {sets} sets of {reps} hits with {rest_s} rest.", "The goal is {target}.",
                     rng.choice(["Tap Start drill when you are ready.", "Tap Start drill to begin."])])


def diagnose(rng: random.Random, level: str, n: dict, w: dict) -> str:
    note = w.get("note")
    if note == "no shots yet":
        return "There are no shots yet. Hit a few balls and ask again."
    if note and note.startswith("too few"):
        return "I need a few more shots before I can spot a pattern. " + rng.choice(KEEP_GOING)
    if note:
        return "Nothing stands out right now. Keep hitting, or ask me for a drill."
    # the model passes the layers on in order and keeps every step as the tip library wrote it (CV-7)
    head = rng.choice(["", "", "Here is what stands out. ", "My read: ", "Here is what I see. "])
    parts = [w[k] for k in ("advice", "target", "measured", "steps", "progress") if k in w]
    tail = rng.choice([" Tap Start drill to practise it.", " A drill for this is ready below.", " Try the drill below to work on it."])
    return head + " ".join(parts) + tail


WRITERS = {"stroke_lab": stroke_lab, "last_shot": last_shot, "session_summary": session_summary, "compare_periods": compare,
           "make_drill": make_drill, "diagnose": diagnose}


def answer(rng: random.Random, tool: str, level: str, numbers: dict, words: dict) -> str:
    return WRITERS[tool](rng, level, numbers, words)


def banned_terms(text: str, level: str) -> list[str]:
    """Terms above `level` in `text` (the TermGuard rule, same whole-word matching)."""
    order = levels.ORDER
    found = []
    for t in levels.TERMS:
        if order.index(t["from"]) > order.index(level):
            pat = r"(?<![A-Za-z])" + r"[\s-]+".join(re.escape(x) for x in re.split(r"[ -]", t["term"])) + r"s?(?![A-Za-z])"
            if re.search(pat, text, re.I):
                found.append(t["term"])
    return found


def valid(text: str, level: str, numbers: dict, words: dict) -> list[str]:
    """Reasons the app's guards would refuse this answer (empty list means fine)."""
    problems = []
    bare = HOLDER.sub(" ", text)
    if re.search(r"\d", bare):
        problems.append("digit")
    if NUMBER_WORDS & set(re.findall(r"[a-z]+", bare.lower())):
        problems.append("number word")
    unknown = set(HOLDER.findall(text)) - set(numbers) - set(words)
    if unknown:
        problems.append(f"unknown placeholder {sorted(unknown)}")
    if banned := banned_terms(bare, level):
        problems.append(f"term above level {banned}")
    return problems
