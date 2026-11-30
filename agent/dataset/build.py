"""Build the coach training data and eval cases (requirements CQ-9, CQ-10, CQ-12, CQ-14).

    uv run --frozen python -m dataset.build                 # writes runs/dataset/{train,dev,test}.jsonl + agent/eval/cases-*.json
    uv run --frozen python -m dataset.build --check         # fail if splits.json no longer matches what the code makes

Every conversation is two training examples, exactly the two prompts CoachEngine sends: pass 1 (pick the tool) and pass 2
(word the answer). Splits are fixed before any training: profiles by a hash of their id, question wordings by a hash of the
template (see questions.py), so dev and test hold players and phrasings the model never saw (principle 10).
"""

from __future__ import annotations

import hashlib
import json
import random
import sys
from pathlib import Path

import tb_agent_tools as tools
from dataset import answers, profiles, promptfmt, questions, toolsim

ROOT = Path(__file__).resolve().parents[2]
SEED = 20261118
SYNTHETIC_PROFILES = 400
PER_PROFILE = 6
SPLITS = ROOT / "agent/dataset/splits.json"
OUT = ROOT / "runs/dataset"
EVAL = ROOT / "agent/eval"
TOOL_WEIGHTS = {"stroke_lab": 18, "last_shot": 8, "session_summary": 8, "compare_periods": 14, "make_drill": 22, "diagnose": 30}
FOCUS_WEIGHTS = {"sweet_spot": 5, "contact_height": 3, "late_fade": 3, "topspin": 4, "slice": 2, "serve": 3, "consistency": 4}
FOLLOW_UP_SHARE = 0.12
LEVELS = ["new", "club", "pro"]


def profile_split(pid: str) -> str:
    if pid.startswith("real-"):
        return "test"  # the one real player only ever tests (one player cannot be split)
    bucket = int(hashlib.sha256(pid.encode()).hexdigest(), 16) % 10
    return "test" if bucket == 0 else "dev" if bucket == 1 else "train"


def pick_stroke(rng: random.Random, p: dict) -> str:
    have = [s for s in profiles.STROKES if s in p["strokes"]]
    return "all" if rng.random() < 0.25 else rng.choice(have)


def result_for(tool: str, args: dict, p: dict, level: str) -> dict:
    unit = p["unit"]
    if tool == "stroke_lab":
        r = toolsim.stroke_lab(p["strokes"][args["stroke"]], args["stroke"], unit)
    elif tool == "last_shot":
        r = toolsim.last_shot(p["last_shot"], unit)
    elif tool == "session_summary":
        r = toolsim.session_summary(p["session"], unit)
    elif tool == "compare_periods":
        r = toolsim.compare(p["strokes"][args["stroke"]], args["stroke"], 7 if args["period"] == "week" else 30, unit)
    elif tool == "make_drill":
        r = toolsim.make_drill(args["focus"], args["stroke"])
    else:
        lab = p["strokes"][args["stroke"]]
        r = toolsim.diagnose_tool(lab, args["stroke"], level, unit, lab.get("gaps"), lab.get("prev"))
    return toolsim.for_level(r, level)


def one_turn(rng: random.Random, p: dict, level: str, split: str, tool: str | None = None) -> dict:
    tool = tool or rng.choices(list(TOOL_WEIGHTS), list(TOOL_WEIGHTS.values()))[0]
    stroke = pick_stroke(rng, p)
    if tool == "diagnose" and rng.random() < 0.75:  # most players ask where there is something to find
        with_tips = [s for s in p["strokes"] if profiles.tips_for(p, s)]
        stroke = rng.choice(with_tips) if with_tips else stroke
    focus = rng.choices(list(FOCUS_WEIGHTS), list(FOCUS_WEIGHTS.values()))[0] if tool == "make_drill" else None
    period = rng.choice(["week", "month"])
    q = questions.make(rng, tool, stroke, split, focus, period)
    return {**q, "result": result_for(tool, q["args"], p, level)}


def conversation(rng: random.Random, p: dict, level: str, split: str, cid: str) -> dict:
    turn = one_turn(rng, p, level, split)
    history: list[tuple[str, str]] = []
    if rng.random() < FOLLOW_UP_SHARE and turn["tool"] in ("stroke_lab", "diagnose") and "all" != turn["args"]["stroke"]:
        first = turn
        reply = answers.answer(rng, first["tool"], level, first["result"]["numbers"], first["result"]["words"])
        history = [("user", first["question"]), ("assistant", toolsim_fill(reply, first["result"]))]
        have = [s for s in profiles.STROKES if s in p["strokes"] and s != first["args"]["stroke"]]
        if first["tool"] == "diagnose" and first["result"]["tips"] and rng.random() < 0.5:
            tip = next(t for t in __import__("tb_agent_tips").TIPS if t["id"] == first["result"]["tips"][0])
            f = questions.follow_up(rng, "drill", first["args"]["stroke"], split)
            args = {"focus": tip["drill_focus"], "stroke": "serve" if tip["drill_focus"] == "serve" else first["args"]["stroke"]}
            turn = {"question": f["question"], "tool": "make_drill", "args": args, "template": f["template"],
                    "result": result_for("make_drill", args, p, level)}
        elif have:
            s2 = rng.choice(have)
            f = questions.follow_up(rng, "stroke", s2, split)
            args = {"stroke": s2}
            turn = {"question": f["question"], "tool": first["tool"], "args": args, "template": f["template"],
                    "result": result_for(first["tool"], args, p, level)}
        else:
            history = []
    return {"id": cid, "profile": p["id"], "source": p["source"], "level": level, "split": split, "history": history, **turn}


def toolsim_fill(text: str, result: dict) -> str:
    return toolsim.fill(text, {**result["numbers"], **result["words"]})


def examples(c: dict, rng: random.Random) -> tuple[list[dict], list[str]]:
    r, level = c["result"], c["level"]
    text = answers.answer(rng, c["tool"], level, r["numbers"], r["words"])
    problems = answers.valid(text, level, r["numbers"], r["words"])
    base = {"conversation": c["id"], "split": c["split"], "level": level, "tool": c["tool"], "profile": c["profile"]}
    call = {**base, "kind": "call", "prompt": promptfmt.pass1(level, c["question"], c["history"]),
            "completion": promptfmt.call_text(c["tool"], c["args"]) + promptfmt.END}
    ans = {**base, "kind": "answer",
           "prompt": promptfmt.pass2(level, c["question"], c["tool"], c["args"], r["numbers"], r["words"], c["history"]),
           "completion": text + promptfmt.END, "tips": r["tips"]}
    return [call, ans], problems


def eval_case(c: dict) -> dict:
    r = c["result"]
    return {"id": c["id"], "level": c["level"], "question": c["question"], "history": c["history"], "template": c["template"],
            "call": {"name": c["tool"], "args": c["args"]}, "numbers": r["numbers"], "words": r["words"], "fallback": r["fallback"],
            "tips": r["tips"], "profile": c["profile"], "source": c["source"]}


def build() -> dict:
    rng = random.Random(SEED)
    plist = [profiles.synthetic_profile(rng, i) for i in range(SYNTHETIC_PROFILES)] + [profiles.real_profile()]
    out: dict[str, dict] = {s: {"examples": [], "cases": [], "rejected": 0, "profiles": 0} for s in ("train", "dev", "test")}
    for p in plist:
        split = profile_split(p["id"])
        out[split]["profiles"] += 1
        for k in range(PER_PROFILE):
            level = LEVELS[(k + int(hashlib.sha256(p["id"].encode()).hexdigest(), 16)) % 3]  # all three levels per player
            c = conversation(rng, p, level, split, f"{p['id']}-{k}")
            ex, problems = examples(c, rng)
            if problems:
                out[split]["rejected"] += 1
                continue
            out[split]["examples"] += ex
            out[split]["cases"].append(eval_case(c))
    return out


def digest(split: dict) -> str:
    return hashlib.sha256("\n".join(json.dumps(e, sort_keys=True) for e in split["examples"]).encode()).hexdigest()


def summary(data: dict) -> dict:
    return {"seed": SEED, "synthetic_profiles": SYNTHETIC_PROFILES, "per_profile": PER_PROFILE,
            "splits": {s: {"profiles": d["profiles"], "conversations": len(d["cases"]), "examples": len(d["examples"]),
                           "rejected": d["rejected"], "sha256": digest(d)} for s, d in data.items()}}


def main() -> int:
    data = build()
    s = summary(data)
    if "--check" in sys.argv:
        ok = SPLITS.exists() and json.loads(SPLITS.read_text()) == s
        print("splits.json is current" if ok else "splits.json is stale: run python -m dataset.build")
        return 0 if ok else 1
    OUT.mkdir(parents=True, exist_ok=True)
    EVAL.mkdir(parents=True, exist_ok=True)
    for name, d in data.items():
        (OUT / f"{name}.jsonl").write_text("".join(json.dumps(e, sort_keys=True) + "\n" for e in d["examples"]))
        if name != "train":
            (EVAL / f"cases-{name}.json").write_text(json.dumps({"split": name, "cases": d["cases"]}, indent=1, sort_keys=True) + "\n")
    SPLITS.write_text(json.dumps(s, indent=2, sort_keys=True) + "\n")
    print(json.dumps(s["splits"], indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
