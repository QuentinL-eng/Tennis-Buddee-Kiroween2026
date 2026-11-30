"""Pick vetted tips for a stroke's stats (requirement CQ-5). The Swift twin is apple/AgentKit/.../Diagnose.swift; both
run the cases in agent/tips/vectors.json (one rule set, two evaluators, one set of test cases)."""

from __future__ import annotations

import operator

import tb_agent_tips as lib

_OPS = {"<": operator.lt, "<=": operator.le, ">": operator.gt, ">=": operator.ge}


def holds(rule: dict, stats: dict[str, float]) -> bool:
    value = stats.get(rule["stat"])
    return value is not None and _OPS[rule["op"]](value, rule["value"])


def gap(tip: dict, stats: dict[str, float]) -> float:
    """How far past its thresholds this tip's stats are, in units of each stat's scale (CV-1). The biggest rule gap counts."""
    return max(abs(stats[r["stat"]] - r["value"]) / lib.STAT_SCALE[r["stat"]] for r in tip["when"])


def diagnose(stroke: str, stats: dict[str, float], tips: list[dict] | None = None) -> list[dict]:
    """Tips that fit, the biggest issue first, at most MAX_TIPS. Empty when there are too few shots or nothing stands out."""
    if stats.get("shots", 0) < lib.MIN_SHOTS:
        return []
    fits = [t for t in (lib.TIPS if tips is None else tips)
            if stroke in t["strokes"] and all(holds(r, stats) for r in t["when"])]
    # problems before praise, then the biggest gap, then the fixed priority, then the id
    fits.sort(key=lambda t: (t["kind"] != "issue", -gap(t, stats), -t["priority"], t["id"]))
    return fits[: lib.MAX_TIPS]
