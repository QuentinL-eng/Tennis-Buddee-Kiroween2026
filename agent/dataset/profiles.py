"""Player profiles for training chats (requirement CQ-12).

A profile is what the app would know about one player: per stroke a `lab` dict (the shape of the app's StrokeLab, see
toolsim.py), a last shot and a last session. Two sources, always labelled:

  real       built from `Smart Racket Data/real_sessions` (one player, 235 shots from the old analysis, most unusable).
             Only speed, spin and spin type are used: the old file's contact offsets have an unconfirmed sign and scale,
             so they are left out rather than guessed (honest data).
  synthetic  drawn from ranges that bracket the real data and common club play. Each one is built to show zero, one or
             two of the tips in agent/tips, and the tip rules in agent/diagnose.py confirm it does.

Ranges are `assumed` until a calibration against more players fits them.
"""

from __future__ import annotations

import json
import random
import statistics as st
from pathlib import Path

import tb_agent_tips as tips_lib
from dataset import toolsim

HERE = Path(__file__).resolve().parent
ANCHOR = HERE / "real_anchor.json"
STROKES = ["forehand", "backhand", "serve", "volley"]
TITLES = ["Evening practice", "Morning hit", "Club rally", "Serve practice", "Lunch break session", "Weekend hit", "Drills with Sam"]
# (mean m/s, sd) of average ball speed, and (low, high) spin rpm, per stroke. Assumed; the forehand and serve sit
# near the real median (93 and 130 km/h = 26 and 36 m/s) pulled toward club level.
BALL = {"forehand": (24.0, 4.0), "backhand": (20.0, 4.0), "serve": (31.0, 5.0), "volley": (14.0, 3.0)}
SPIN = {"forehand": (1100, 2600), "backhand": (900, 2300), "serve": (1500, 2800), "volley": (300, 800)}
# what each archetype pushes past its tip rule (keys are tip ids; "neutral" pushes nothing)
ARCHETYPES = ["neutral"] * 4 + [t["id"] for t in tips_lib.TIPS]


def build_anchor(data_dir: Path) -> dict:
    """Summarise the real sessions (run once; the result is committed so tests need no data folder)."""
    rows = []
    for f in sorted((data_dir / "real_sessions").glob("*.shots.jsonl")):
        rows += [json.loads(line) for line in f.read_text().splitlines() if line.strip()]
    out = {"source": "Smart Racket Data/real_sessions/*.shots.jsonl", "shots": len(rows),
           "note": "Old-firmware analysis of one player. Usable means gyro not saturated and ball speed over 30 km/h."}
    for stroke in STROKES:
        r = [x for x in rows if x["type"] == stroke and not x["gyroSaturated"] and x["ballSpeedKmh"] > 30]
        if r:
            out[stroke] = {"usable": len(r), "ball_ms": round(st.median(x["ballSpeedKmh"] for x in r) / 3.6, 1),
                           "spin_rpm": round(st.median(x["spinRPM"] for x in r)),
                           "flat_share": round(sum(x["spin"] == "flat" for x in r) / len(r), 2)}
    return out


def real_profile() -> dict:
    a = json.loads(ANCHOR.read_text())
    strokes = {}
    for s in STROKES:
        if s in a:
            strokes[s] = {"shot_count": a[s]["usable"], "average_ball": a[s]["ball_ms"], "average_spin_rpm": float(a[s]["spin_rpm"]),
                          "flat_share": a[s]["flat_share"], "most_spin": ["Flat" if a[s]["flat_share"] >= 0.5 else "Topspin", 0.5],
                          "sweet_rate": None, "average_along": None, "average_across": None, "ball_spread": None,
                          "ball_change": None, "spin_change_rpm": None, "drop": None, "gaps": None}
    return _finish({"id": "real-001", "source": "real", "unit": "kmh", "strokes": strokes, "archetype": "real"})


def _lab(rng: random.Random, stroke: str) -> dict:
    mu, sd = BALL[stroke]
    ball = max(8.0, rng.gauss(mu, sd))
    lo, hi = SPIN[stroke]
    flat = rng.uniform(0.15, 0.6)
    lab = {"shot_count": rng.choice([8, 14, 25, 40, 60, 90, 140, 220]), "sweet_rate": rng.uniform(0.52, 0.68),
           "average_along": rng.uniform(-0.011, 0.011), "average_across": rng.uniform(-0.011, 0.011), "average_ball": ball,
           "average_spin_rpm": rng.uniform(max(lo, 1100 if stroke in ("forehand", "backhand") else lo), hi),
           "flat_share": flat, "most_spin": ["Flat", flat] if flat > 0.5 else ["Topspin", 1 - flat - 0.1],
           "ball_spread": rng.uniform(0.05, 0.16), "ball_change": rng.choice([None, rng.uniform(-0.035, 0.035) * ball]),
           "spin_change_rpm": rng.choice([None, rng.uniform(-150, 150)]), "drop": None}
    return {k: (round(v, 4) if isinstance(v, float) else v) for k, v in lab.items()}


def _gaps(rng: random.Random, lab: dict) -> list | None:
    """Best-vs-worst gaps as the app's compare would report them (delta = mean of best minus mean of worst).

    With 30 shots or more there are gaps; most are small noise, and about a third of the time one or two are real. Spin is
    left out: shots ranked by spin never compare spin with itself (BestWorst.gaps)."""
    if lab["shot_count"] < tips_lib.COMPARE["min_shots"]:
        return None
    q = tips_lib.COMPARE["quantities"]
    out = []
    real = rng.sample(list(q), rng.choice([0, 0, 1, 2])) if rng.random() < 0.7 else []
    for name, spec in q.items():
        big = name in real
        size = spec["floor"] * (rng.uniform(1.2, 3.0) if big else rng.uniform(0.0, 0.9))
        out.append([name, round(rng.choice([-1, 1]) * size, 2)])
    return out


def _push(rng: random.Random, lab: dict, tip_id: str, stroke: str) -> None:
    b = lab["average_ball"]
    sign = rng.choice([-1, 1])
    if tip_id == "tip.hits_toward_tip":
        lab["average_along"] = round(rng.uniform(0.02, 0.05), 4)
    elif tip_id == "tip.hits_toward_throat":
        lab["average_along"] = round(-rng.uniform(0.02, 0.05), 4)
    elif tip_id == "tip.hits_off_side":
        lab["average_across"] = round(sign * rng.uniform(0.02, 0.04), 4)
    elif tip_id in ("tip.low_sweet_rate", "tip.serve_off_middle"):
        lab["sweet_rate"] = round(rng.uniform(0.2, 0.46), 4)
    elif tip_id == "tip.sweet_rate_up":
        lab["sweet_rate"] = round(rng.uniform(0.72, 0.9), 4)
    elif tip_id == "tip.low_spin":
        lab["average_spin_rpm"] = round(rng.uniform(400, 950), 1)
    elif tip_id == "tip.mostly_flat":
        lab["flat_share"] = round(rng.uniform(0.72, 0.95), 4)
        lab["most_spin"] = ["Flat", lab["flat_share"]]
    elif tip_id == "tip.late_fade":
        lab["drop"] = [rng.randint(20, 90), round(rng.uniform(0.06, 0.15), 4)]
    elif tip_id == "tip.speed_down":
        lab["ball_change"] = round(-rng.uniform(0.06, 0.15) * b, 4)
    elif tip_id == "tip.speed_up":
        lab["ball_change"] = round(rng.uniform(0.06, 0.15) * b, 4)
    elif tip_id == "tip.uneven_speed":
        lab["ball_spread"] = round(rng.uniform(0.22, 0.35), 4)
    if tip_id != "neutral" and lab["shot_count"] < tips_lib.MIN_SHOTS:
        lab["shot_count"] = rng.choice([40, 60, 90])  # a tip needs enough shots to show


def _history(rng: random.Random, lab: dict, tip_id: str) -> dict | None:
    """The tip's stat at a last check, for the progress line: better, worse or about the same as now."""
    tip = next(t for t in tips_lib.TIPS if t["id"] == tip_id)
    if not tip.get("target") or rng.random() > 0.4:
        return None
    stat = tip["target"]["stat"]
    now = toolsim.diagnose_stats(lab).get(stat)
    if now is None:
        return None
    return {tip_id: round(now + rng.choice([-1, 0, 1]) * rng.uniform(0.2, 3.0) * tips_lib.STAT_SCALE[stat], 2)}


def _all(strokes: dict) -> dict:
    """The 'all strokes' lab: shot-weighted means over the strokes."""
    n = sum(s["shot_count"] for s in strokes.values())

    def mean(key):
        have = [(s["shot_count"], s[key]) for s in strokes.values() if s.get(key) is not None]
        return round(sum(w * v for w, v in have) / sum(w for w, _ in have), 4) if have else None

    drops = [s["drop"] for s in strokes.values() if s.get("drop")]
    flat = mean("flat_share")
    return {"shot_count": n, "sweet_rate": mean("sweet_rate"), "average_along": mean("average_along"),
            "average_across": mean("average_across"), "average_ball": mean("average_ball"),
            "average_spin_rpm": mean("average_spin_rpm"), "flat_share": flat,
            "most_spin": None if flat is None else (["Flat", flat] if flat > 0.5 else ["Topspin", round(1 - flat, 4)]),
            "ball_spread": mean("ball_spread"), "ball_change": mean("ball_change"), "spin_change_rpm": mean("spin_change_rpm"),
            "drop": max(drops, key=lambda d: d[1]) if drops else None, "gaps": None}


def _finish(p: dict) -> dict:
    strokes = p["strokes"]
    p["strokes"] = {**strokes, "all": _all(strokes)}
    top = max(strokes, key=lambda s: strokes[s]["shot_count"])
    ball = p["strokes"]["all"]["average_ball"]
    p["last_shot"] = {"stroke": STROKES.index(top), "spin": 1 if (strokes[top]["flat_share"] or 0) > 0.5 else 0,
                      "ball_speed": strokes[top]["average_ball"], "along": strokes[top].get("average_along") or 0.0,
                      "across": strokes[top].get("average_across") or 0.0}
    p["session"] = {"title": TITLES[sum(map(ord, p["id"])) % len(TITLES)], "shots": min(120, p["strokes"]["all"]["shot_count"]),
                    "seconds": 60.0 * (10 + p["strokes"]["all"]["shot_count"] % 50), "swing": round(ball * 0.7, 2) if ball else None,
                    "ball": ball, "top_stroke": top}
    return p


def synthetic_profile(rng: random.Random, index: int) -> dict:
    archetype = rng.choice(ARCHETYPES)
    strokes = {}
    for s in rng.sample(STROKES, rng.randint(2, 4)):
        strokes[s] = _lab(rng, s)
    # the archetype lands on a stroke the tip is written for
    if archetype != "neutral":
        tip = next(t for t in tips_lib.TIPS if t["id"] == archetype)
        options = [s for s in STROKES if s in tip["strokes"]]
        s = rng.choice(options)
        strokes.setdefault(s, _lab(rng, s))
        _push(rng, strokes[s], archetype, s)
        strokes[s]["prev"] = _history(rng, strokes[s], archetype)
    for lab in strokes.values():
        lab["gaps"] = _gaps(rng, lab)
    return _finish({"id": f"syn-{index:04d}", "source": "synthetic", "unit": rng.choice(["mph", "kmh"]), "strokes": strokes,
                    "archetype": archetype})


def tips_for(profile: dict, stroke: str) -> list[str]:
    """Tip ids the rules give this stroke of this profile (the same rules the app runs)."""
    from diagnose import diagnose

    lab = profile["strokes"][stroke]
    return [t["id"] for t in diagnose(stroke, toolsim.diagnose_stats(lab))]


if __name__ == "__main__":
    import sys

    if len(sys.argv) == 3 and sys.argv[1] == "--anchor":
        ANCHOR.write_text(json.dumps(build_anchor(Path(sys.argv[2])), indent=2, sort_keys=True) + "\n")
        print(f"wrote {ANCHOR}")
    else:
        sys.exit('usage: python -m dataset.profiles --anchor "<path to Smart Racket Data>"')
