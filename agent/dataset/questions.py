"""Player questions with the tool call a good coach makes for each (requirements CQ-9, CQ-10, CQ-14).

Every question comes from a phrasing template. Templates are split train / dev / test by a hash of the template text, so
the dev and test questions use wordings the model never trained on. Each question carries its expected call.
"""

from __future__ import annotations

import hashlib
import random

OPENERS = ["", "", "", "Hey coach, ", "Quick question: ", "Okay, ", "Coach, ", "So, ", "Right, "]
STROKES = ["forehand", "backhand", "serve", "volley"]
PLURAL = {"forehand": "forehands", "backhand": "backhands", "serve": "serves", "volley": "volleys"}
PERIODS = {"week": "this week", "month": "this month"}

STROKE_LAB = [
    "How is my {s}?", "How's my {s} going?", "Where do my {p} hit the strings?", "Am I hitting the middle of the strings on my {s}?",
    "Show me my {s} stats.", "How am I doing with my {s}?", "What are my {s} numbers like?", "Give me a rundown of my {s}.",
    "Do my {p} land in the middle?", "What does my {s} look like lately?", "Is my {s} any good?", "How do my {p} look?",
    "Break down my {s}.", "Tell me about my {s} contact.", "How hard do I hit my {p}?", "Am I hitting the sweet spot on my {s}?",
    "What is my {s} sweet-spot rate?", "Where does my {s} make contact?",
]
STROKE_LAB_ALL = [
    "How is my game overall?", "How are my shots?", "Give me an overview of my game.", "How am I playing?",
    "What do my numbers look like?", "How is my tennis lately?", "Show me my overall stats.", "How is everything looking?",
]
LAST_SHOT = [
    "How was my last shot?", "What happened on that last hit?", "Was my latest shot any good?", "Tell me about the shot I just hit.",
    "How was that one?", "Where did that last ball hit the strings?", "What was my last swing like?", "Rate my last hit.",
    "Break down the last shot.", "How did that shot go?", "Check my last hit.", "That last one felt odd. What happened?",
]
SESSION = [
    "How was my last session?", "Sum up today's practice.", "How did practice go?", "Give me a summary of my session.",
    "How was my workout?", "Recap my last session.", "How did I do today?", "What did I do in my last session?",
    "Summarise my hit.", "Tell me about today's session.", "How was practice?", "Give me the numbers from my session.",
]
COMPARE = [
    "Is my {s} getting better {t}?", "Did my {s} improve {t}?", "How does {t} compare with before for my {s}?",
    "Am I improving on my {s} {t}?", "Is my {s} better or worse {t}?", "Has my {s} changed {t}?", "Compare my {s} {t} with before.",
    "Any progress on my {s} {t}?", "Is my {s} progressing {t}?", "Is my {s} faster {t}?",
]
COMPARE_ALL = [
    "Am I getting better {t}?", "Did I improve {t}?", "How does {t} compare with before?", "Am I improving {t}?",
    "Is my game better or worse {t}?", "Any progress {t}?", "Has anything changed {t}?",
]
DRILL = [
    "Make me a drill for {f}{on}.", "Give me a drill for {f}{on}.", "Can you set up practice for {f}{on}?", "I want a drill for {f}{on}.",
    "Build me an exercise for {f}{on}.", "Drill for {f}{on}, please.", "What can I practise for {f}{on}?", "Set me a drill: {f}{on}.",
]
FOCUS = {
    "sweet_spot": ["hitting the middle of the strings", "hitting the sweet spot", "finding the middle"],
    "contact_height": ["hitting too close to the tip", "my hits landing near the throat", "contact too high on the strings"],
    "late_fade": ["getting tired late in a session", "my swing slowing down late", "keeping my speed up late in sessions"],
    "topspin": ["more topspin", "more spin", "brushing up the ball"],
    "slice": ["slice", "a better slice", "cutting under the ball"],
    "serve": ["my serve", "my serving rhythm", "my toss"],
    "consistency": ["more consistency", "steadier hitting", "fewer misses"],
}
DIAGNOSE = [
    "What should I work on with my {s}?", "What am I doing wrong with my {s}?", "Any tips for my {s}?", "How can I fix my {s}?",
    "What is my biggest weakness on the {s}?", "Why do I keep missing the middle with my {s}?", "How can I improve my {s}?",
    "Coach me on my {s}.", "What is holding my {s} back?", "What's wrong with my {s}?", "Help me with my {s}.",
    "What would you change about my {s}?",
]
DIAGNOSE_ALL = [
    "What should I work on?", "What am I doing wrong?", "Any tips for me?", "How can I get better?", "What is holding me back?",
    "What is my biggest weakness?", "Where can I improve?", "Coach me.",
]
FOLLOW_STROKE = ["And my {s}?", "What about my {s}?", "Same for my {s}?", "Now my {s}, please."]
FOLLOW_DRILL = ["Give me a drill for that.", "Can you make a drill for that?", "What drill fixes that?", "Set me a drill for that."]


def split_of(template: str) -> str:
    """train / dev / test from a hash of the template text, fixed forever (principle 10)."""
    bucket = int(hashlib.sha256(template.encode()).hexdigest(), 16) % 10
    return "test" if bucket == 0 else "dev" if bucket == 1 else "train"


def _dress(rng: random.Random, filled: str, raw: str) -> tuple[str, str]:
    """Adds an opener. The split key is the opener plus the RAW template, so one wording never sits in two splits."""
    opener = rng.choice(OPENERS)
    text = opener + (filled[0].lower() + filled[1:] if opener else filled)
    return text, opener + "|" + raw


def make(rng: random.Random, tool: str, stroke: str, split: str, focus: str | None = None, period: str | None = None) -> dict:
    """One question for `tool`, with a phrasing from `split`. Retries the draw until the template belongs to `split`."""
    for _ in range(400):
        if tool == "stroke_lab":
            core = rng.choice(STROKE_LAB_ALL if stroke == "all" else STROKE_LAB)
            q, key = _dress(rng, core.format(s=stroke, p=PLURAL.get(stroke, "shots")), core)
            args = {"stroke": stroke}
        elif tool == "last_shot":
            core = rng.choice(LAST_SHOT)
            q, key = _dress(rng, core, core)
            args = {}
        elif tool == "session_summary":
            core = rng.choice(SESSION)
            q, key = _dress(rng, core, core)
            args = {}
        elif tool == "compare_periods":
            core = rng.choice(COMPARE_ALL if stroke == "all" else COMPARE)
            q, key = _dress(rng, core.format(s=stroke, p=PLURAL.get(stroke, "shots"), t=PERIODS[period]), core)
            args = {"stroke": stroke, "period": period}
        elif tool == "make_drill":
            core = rng.choice(DRILL)
            phrase = rng.choice(FOCUS[focus])
            on = "" if stroke == "all" or focus == "serve" else f" on my {stroke}"
            q, key = _dress(rng, core.format(f=phrase, on=on), core)
            args = {"focus": focus, "stroke": "serve" if focus == "serve" else stroke}
        elif tool == "diagnose":
            core = rng.choice(DIAGNOSE_ALL if stroke == "all" else DIAGNOSE)
            q, key = _dress(rng, core.format(s=stroke, p=PLURAL.get(stroke, "shots")), core)
            args = {"stroke": stroke}
        else:
            raise ValueError(tool)
        if split_of(key) == split:
            return {"question": q, "tool": tool, "args": args, "template": key}
    raise RuntimeError(f"no {split} template for {tool}")


def follow_up(rng: random.Random, kind: str, stroke: str, split: str) -> dict:
    """A follow-up that needs the earlier turn: another stroke ("stroke") or a drill for the tip just given ("drill")."""
    pool = FOLLOW_STROKE if kind == "stroke" else FOLLOW_DRILL
    for _ in range(400):
        core = rng.choice(pool)
        q, key = _dress(rng, core.format(s=stroke) if kind == "stroke" else core, core)
        if split_of(key) == split:
            return {"question": q, "template": key}
    raise RuntimeError(f"no {split} follow-up template")
