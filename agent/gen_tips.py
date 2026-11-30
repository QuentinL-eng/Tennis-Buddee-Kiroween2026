"""Generate the coach tip library from agent/tips/*.yaml (requirements CQ-4, CQ-5, CQ-6, CV-1 to CV-8, one source).

    uv run --frozen python agent/gen_tips.py             # write generated files
    uv run --frozen python agent/gen_tips.py --check     # fail if they are stale
    uv run --frozen python agent/gen_tips.py --sheet     # write runs/tip-review-sheet.md for the reviewer

A tip has three layers: the issue (when, cue), the exact change (target) and how to do it (coached steps, plus a measured
best-vs-worst compare). The checks here are the ones a bad tip must not pass: digits or number words in text, unknown
placeholders, a missing level, a text that uses a tennis word above its own level, an unknown stat, metric, stroke or drill
focus, a half-signed review.
"""

from __future__ import annotations

import hashlib
import json
import pprint
import re
import sys
from pathlib import Path

import yaml

from numberwords import NUMBER_WORDS

ROOT = Path(__file__).resolve().parent
TIPS = ROOT / "tips"
SWIFT = ROOT / "generated/swift/AgentTools/AgentTips.swift"
PY = ROOT / "generated/python/tb_agent_tips.py"
SHEET = ROOT.parent / "runs/tip-review-sheet.md"
LEVELS = ["new", "club", "pro"]
STEPS = ["change", "feel", "check"]
PLACEHOLDER = re.compile(r"\{([a-z_0-9]+)\}")
OPS = {"<": "less", "<=": "lessOrEqual", ">": "greater", ">=": "greaterOrEqual"}
FIELDS = ("id", "title", "strokes", "kind", "priority", "when", "cause", "fix", "cue", "target", "measure", "coached",
          "drill_focus", "provenance", "reviewed_by", "reviewed_on")


def camel(s: str) -> str:
    p = s.split("_")
    return p[0] + "".join(w.title() for w in p[1:])


def load() -> tuple[dict, list[dict]]:
    config = yaml.safe_load((TIPS / "config.yaml").read_text())
    tools = yaml.safe_load((ROOT / "tools.yaml").read_text())
    levels = yaml.safe_load((ROOT / "levels.yaml").read_text())
    diagnose = next(t for t in tools["tools"] if t["name"] == "diagnose")
    facts = {f["name"] for f in diagnose["facts"]}
    unknown = set(config["placeholders"]) - facts
    if unknown:
        raise SystemExit(f"config placeholders are not diagnose facts: {sorted(unknown)}")
    tips, ids = [], set()
    for path in sorted(TIPS.glob("*.yaml")):
        if path.name == "config.yaml":
            continue
        tip = yaml.safe_load(path.read_text())
        check(tip, path.name, config, tools, levels)
        if tip["id"] in ids:
            raise SystemExit(f"{path.name}: duplicate id {tip['id']}")
        ids.add(tip["id"])
        tips.append(tip)
    tips.sort(key=lambda t: (-t["priority"], t["id"]))
    return config, tips


def term_in(text: str, term: str) -> bool:
    t = text.lower().replace("-", " ")
    return re.search(r"(?<![a-z])" + re.escape(term.replace("-", " ")) + r"s?(?![a-z])", t) is not None


def check_text(text: str, where: str, level: str | None, config: dict, levels: dict, fail) -> None:
    """Model-visible text: no digits, no number words, known placeholders, no tennis word above the level."""
    if not isinstance(text, str) or not text.strip():
        fail(f"{where}: empty")
    if re.search(r"\d", text) or "{" in PLACEHOLDER.sub("", text):
        fail(f"{where}: digits or a malformed placeholder")
    spelled = NUMBER_WORDS & set(re.findall(r"[a-z]+", PLACEHOLDER.sub(" ", text).lower()))
    if spelled:
        fail(f"{where} has number words the app refuses in model text: {sorted(spelled)}")
    bad = set(PLACEHOLDER.findall(text)) - set(config["placeholders"])
    if bad:
        fail(f"{where}: unknown placeholders {sorted(bad)}")
    for t in levels["terms"]:
        if level and LEVELS.index(t["from"]) > LEVELS.index(level) and term_in(text, t["term"]):
            fail(f"{where} uses '{t['term']}', a {t['from']} word")


def check(tip: dict, name: str, config: dict, tools: dict, levels: dict) -> None:
    def fail(msg: str):
        raise SystemExit(f"{name}: {msg}")

    for key in FIELDS:
        if key not in tip and key not in ("reviewed_by", "reviewed_on", "target", "measure"):
            fail(f"missing {key}")
    if not tip["id"].startswith("tip.") or name != tip["id"][4:] + ".yaml":
        fail("id must be tip.<file name>")
    if not set(tip["strokes"]) <= set(tools["enums"]["stroke"]):
        fail("unknown stroke")
    if tip["drill_focus"] not in tools["enums"]["focus"]:
        fail("unknown drill_focus")
    if tip["provenance"] not in ("measured", "fitted", "assumed"):
        fail("provenance must be measured, fitted or assumed")
    if tip["kind"] not in ("issue", "praise"):
        fail("kind must be issue or praise")
    if not tip["when"]:
        fail("a tip needs at least one rule")
    for c in tip["when"]:
        if c["stat"] not in config["stats"] or c["op"] not in config["ops"] or not isinstance(c["value"], (int, float)):
            fail(f"bad rule {c}")
    if list(tip["cue"]) != LEVELS:
        fail("cue needs new, club, pro in that order")
    if (tip.get("reviewed_by") is None) != (tip.get("reviewed_on") is None):
        fail("reviewed_by and reviewed_on go together")
    for field in ("title", "cause", "fix"):
        if re.search(r"\d", tip[field]):
            fail(f"digit in {field}")
    for level in LEVELS:
        check_text(tip["cue"][level], f"cue.{level}", level, config, levels, fail)
    if len({frozenset(PLACEHOLDER.findall(tip["cue"][lv])) for lv in LEVELS}) != 1:
        fail("all three cues must use the same placeholders (same facts at every level)")

    # layer 2: the exact change (CV-2, CV-3)
    target = tip.get("target")
    if tip["kind"] == "praise" and target:
        fail("a praise tip has no target")
    if tip["kind"] == "issue":
        if not target:
            fail("an issue tip needs a target")
        if target["stat"] not in config["stats"] or not isinstance(target["goal"], (int, float)):
            fail(f"bad target {target}")
        if target["unit"] != config["stats"][target["stat"]]["unit"]:
            fail("target unit must match the stat's unit")
        if target["provenance"] not in ("measured", "fitted", "assumed"):
            fail("target provenance must be measured, fitted or assumed")
        if list(target["cue"]) != LEVELS:
            fail("target cue needs new, club, pro in that order")
        if list(target.get("noun", {})) != LEVELS:
            fail("target noun needs new, club, pro in that order")
        for level in LEVELS:
            check_text(target["cue"][level], f"target.cue.{level}", level, config, levels, fail)
            check_text(target["noun"][level], f"target.noun.{level}", level, config, levels, fail)
        if len({frozenset(PLACEHOLDER.findall(target["cue"][lv])) for lv in LEVELS}) != 1:
            fail("all three target cues must use the same placeholders")

    # layer 3, measured: what the best and worst shots are ranked by (CV-4)
    measure = tip.get("measure")
    if measure:
        if measure["metric"] not in config["metrics"]:
            fail(f"unknown metric {measure['metric']}")
        for k in ("best", "worst"):
            check_text(measure[k], f"measure.{k}", "new", config, levels, fail)

    # layer 3, coached: change, feel and check, written per level (CV-6)
    coached = tip["coached"]
    if list(coached) != LEVELS:
        fail("coached needs new, club, pro in that order")
    for level in LEVELS:
        if list(coached[level]) != STEPS:
            fail(f"coached.{level} needs {STEPS} in that order")
        for step in STEPS:
            check_text(coached[level][step], f"coached.{level}.{step}", level, config, levels, fail)


def swift(config: dict, tips: list[dict], sha: str) -> str:
    stats, cmp = config["stats"], config["compare"]
    out = ["// GENERATED, DO NOT EDIT. Source: agent/tips/*.yaml", f"// tips sha256 {sha}",
           "// Regenerate with `make agent-tools`.", "", "public enum TipStat: String, CaseIterable, Sendable {"]
    out += [f"    case {camel(s)} = \"{s}\"" for s in stats]
    out += ["", "    /// Which way is better: \"higher\", \"lower\", or \"nearer\" (closer to the goal), for the progress line.",
            "    public var better: String {", "        switch self {"]
    out += [f"        case .{camel(s)}: {json.dumps(v.get('better', 'higher'))}" for s, v in stats.items()]
    out += ["        }", "    }", "", "    /// The size of one clear step in this stat; the gap score counts in these (CV-1). 0 when not scored.",
            "    public var scale: Double {", "        switch self {"]
    out += [f"        case .{camel(s)}: {float(v.get('scale', 0))}" for s, v in stats.items()]
    out += ["        }", "    }", "", "    public var unit: String {", "        switch self {"]
    out += [f"        case .{camel(s)}: {json.dumps(v['unit'])}" for s, v in stats.items()]
    out += ["        }", "    }", "}", "", "public enum TipOp: String, Sendable {"]
    out += [f"    case {OPS[o]} = {json.dumps(o)}" for o in config["ops"]]
    out += ["}", "", "public enum TipKind: String, Sendable { case issue, praise }", "",
            "public enum TipMetric: String, Sendable {"]
    out += [f"    case {camel(m)} = \"{m}\"" for m in config["metrics"]]
    out += ["", "    /// True when a smaller value is the better shot.", "    public var lowerIsBetter: Bool {", "        switch self {"]
    out += [f"        case .{camel(m)}: {'true' if v['better'] == 'lower' else 'false'}" for m, v in config["metrics"].items()]
    out += ["        }", "    }", "}", "",
            "/// A quantity the best-vs-worst compare may report (CV-4). A gap under `floor` is noise (CV-5).",
            "public enum GapQuantity: String, CaseIterable, Sendable {"]
    out += [f"    case {camel(q)} = \"{q}\"" for q in cmp["quantities"]]
    for prop, key in (("floor", "floor"), ("label", "label"), ("up", "up"), ("down", "down")):
        out += ["", f"    public var {prop}: {'Double' if prop == 'floor' else 'String'} {{", "        switch self {"]
        out += [f"        case .{camel(q)}: {float(v[key]) if prop == 'floor' else json.dumps(v[key])}" for q, v in cmp["quantities"].items()]
        out += ["        }", "    }"]
    out += ["}", "", "public enum CompareConfig {", f"    public static let minShots = {cmp['min_shots']}",
            f"    public static let fraction = {float(cmp['fraction'])}", f"    public static let maxReported = {cmp['max_reported']}", "}", "",
            "public struct TipRule: Equatable, Sendable {", "    public let stat: TipStat", "    public let op: TipOp",
            "    public let value: Double", "}", "",
            "/// The exact change a tip asks for (CV-2). Goal values are `assumed` until fitted (CV-3).",
            "public struct TipTarget: Equatable, Sendable {", "    public let stat: TipStat", "    public let goal: Double",
            "    public let cueNew: String", "    public let cueClub: String", "    public let cuePro: String",
            "    public let nounNew: String", "    public let nounClub: String", "    public let nounPro: String", "",
            "    public func cue(_ level: PlayerLevel) -> String {", "        switch level { case .new: cueNew; case .club: cueClub; case .pro: cuePro }",
            "    }", "",
            "    /// What the target measures, in words for the level (for the progress line).",
            "    public func noun(_ level: PlayerLevel) -> String {", "        switch level { case .new: nounNew; case .club: nounClub; case .pro: nounPro }",
            "    }", "}", "",
            "public struct TipMeasure: Equatable, Sendable {", "    public let metric: TipMetric", "    public let best: String",
            "    public let worst: String", "}", "",
            "/// Coached steps: a body or footwork change, a feel cue and a check (CV-6).",
            "public struct CoachedSteps: Equatable, Sendable {", "    public let change: String", "    public let feel: String",
            "    public let check: String", "}", "",
            "/// One vetted piece of advice (CQ-4). `reviewedBy` is nil until a person signs it (CQ-6).",
            "public struct Tip: Equatable, Sendable, Identifiable {", "    public let id: String", "    public let title: String",
            "    public let strokes: [ToolStroke]", "    public let kind: TipKind", "    public let priority: Int",
            "    public let when: [TipRule]", "    public let cause: String", "    public let fix: String",
            "    public let cueNew: String", "    public let cueClub: String", "    public let cuePro: String",
            "    public let target: TipTarget?", "    public let measure: TipMeasure?",
            "    public let stepsNew: CoachedSteps", "    public let stepsClub: CoachedSteps", "    public let stepsPro: CoachedSteps",
            "    public let drillFocus: ToolFocus", "    public let provenance: String", "    public let reviewedBy: String?",
            "    public let reviewedOn: String?", "",
            "    /// The advice for a player level, with `{placeholders}` still in it.",
            "    public func cue(_ level: PlayerLevel) -> String {", "        switch level { case .new: cueNew; case .club: cueClub; case .pro: cuePro }", "    }", "",
            "    public func steps(_ level: PlayerLevel) -> CoachedSteps {",
            "        switch level { case .new: stepsNew; case .club: stepsClub; case .pro: stepsPro }", "    }", "}", "",
            "public enum TipLibrary {", f"    public static let minShots = {config['min_shots']}", f"    public static let maxTips = {config['max_tips']}",
            "    /// A \"near the middle\" drill counts a hit within this many cm of the sweet spot (CV-9, assumed).",
            f"    public static let nearMiddleCm = {float(config['drill']['near_middle_cm'])}",
            "    /// Every tip, highest priority first.", "    public static let all: [Tip] = ["]
    q = json.dumps
    for t in tips:
        rules = ", ".join(f"TipRule(stat: .{camel(c['stat'])}, op: .{OPS[c['op']]}, value: {float(c['value'])})" for c in t["when"])
        strokes = ", ".join("." + camel(s) for s in t["strokes"])
        tg, ms = t.get("target"), t.get("measure")
        target = "nil" if not tg else (f"TipTarget(stat: .{camel(tg['stat'])}, goal: {float(tg['goal'])}, cueNew: {q(tg['cue']['new'])}, "
                                        f"cueClub: {q(tg['cue']['club'])}, cuePro: {q(tg['cue']['pro'])}, nounNew: {q(tg['noun']['new'])}, "
                                        f"nounClub: {q(tg['noun']['club'])}, nounPro: {q(tg['noun']['pro'])})")
        measure = "nil" if not ms else f"TipMeasure(metric: .{camel(ms['metric'])}, best: {q(ms['best'])}, worst: {q(ms['worst'])})"

        def steps(level):
            s = t["coached"][level]
            return f"CoachedSteps(change: {q(s['change'])}, feel: {q(s['feel'])}, check: {q(s['check'])})"
        by, on = t.get("reviewed_by"), t.get("reviewed_on")
        out += ["        Tip(", f"            id: {q(t['id'])}, title: {q(t['title'])}, strokes: [{strokes}], kind: .{t['kind']},",
                f"            priority: {t['priority']}, when: [{rules}],", f"            cause: {q(t['cause'])}, fix: {q(t['fix'])},",
                f"            cueNew: {q(t['cue']['new'])},", f"            cueClub: {q(t['cue']['club'])},", f"            cuePro: {q(t['cue']['pro'])},",
                f"            target: {target},", f"            measure: {measure},",
                f"            stepsNew: {steps('new')},", f"            stepsClub: {steps('club')},", f"            stepsPro: {steps('pro')},",
                f"            drillFocus: .{camel(t['drill_focus'])}, provenance: {q(t['provenance'])},",
                f"            reviewedBy: {q(by) if by else 'nil'}, reviewedOn: {q(on) if on else 'nil'}),"]
    out += ["    ]", "", "    /// The tips the app may show. A tip nobody has signed is a draft: release builds leave it out (CQ-6).",
            "    public static var shipped: [Tip] {", "        #if DEBUG", "        all", "        #else",
            "        all.filter { $0.reviewedBy != nil }", "        #endif", "    }", "}", ""]
    return "\n".join(out)


def python(config: dict, tips: list[dict], sha: str) -> str:
    data = [{k: t.get(k) for k in FIELDS} for t in tips]
    stats = config["stats"]
    return "\n".join([
        "# GENERATED, DO NOT EDIT. Source: agent/tips/*.yaml", f"# tips sha256 {sha}",
        "# Regenerate with `make agent-tools`.", "",
        f"MIN_SHOTS = {config['min_shots']}", f"MAX_TIPS = {config['max_tips']}", f"NEAR_MIDDLE_CM = {float(config['drill']['near_middle_cm'])}",
        f"STATS = {list(stats)!r}", f"STAT_SCALE = {({s: float(v.get('scale', 0)) for s, v in stats.items()})!r}",
        f"STAT_UNIT = {({s: v['unit'] for s, v in stats.items()})!r}", f"STAT_BETTER = {({s: v.get('better', 'higher') for s, v in stats.items()})!r}", f"PLACEHOLDERS = {config['placeholders']!r}",
        f"COMPARE = {pprint.pformat(config['compare'], width=110, sort_dicts=False)}",
        f"METRICS = {pprint.pformat(config['metrics'], width=110, sort_dicts=False)}",
        f"TIPS = {pprint.pformat(data, width=110, sort_dicts=False)}", ""])


def sheet(config: dict, tips: list[dict]) -> str:
    out = ["# Tennis Buddee coach tips: review sheet", "",
           "Please read each tip. Mark it OK, CHANGE (write what) or REMOVE. Your name and the date go in the tip file "
           "(`reviewed_by`, `reviewed_on`). Tips nobody has signed do not ship in the release app.", "",
           "Numbers in `{braces}` are filled in by the app from the player's own shots. The thresholds and goals are guesses "
           "(assumed) until a coach confirms them.", "",
           "Each tip has three layers: **the issue**, **the exact change** (target) and **how to do it** (coached steps: "
           "a body or footwork change, a feel cue and a check). The racket cannot see feet or body, so please judge the steps "
           "as coaching, not as measured fact. When the shots allow it, the app also shows what differs between the "
           "player's best and worst shots.", ""]
    for t in tips:
        rules = "; ".join(f"{c['stat']} {c['op']} {c['value']}" for c in t["when"])
        out += [f"## {t['title']}  (`{t['id']}`, {t['kind']})", f"- Strokes: {', '.join(t['strokes'])}",
                f"- Shown when: {rules}  (provenance: {t['provenance']})", f"- Cause: {t['cause']}", f"- Fix: {t['fix']}",
                f"- Issue, new player: {t['cue']['new']}", f"- Issue, club player: {t['cue']['club']}", f"- Issue, pro: {t['cue']['pro']}"]
        if t.get("target"):
            g = t["target"]
            out += [f"- Target: {g['stat']} to {g['goal']} {g['unit']} ({g['provenance']})", f"  - new: {g['cue']['new']}",
                    f"  - club: {g['cue']['club']}", f"  - pro: {g['cue']['pro']}"]
        if t.get("measure"):
            out += [f"- Compared: {t['measure']['best']} against {t['measure']['worst']}"]
        for lv in LEVELS:
            s = t["coached"][lv]
            out += [f"- Coached steps, {lv}:", f"  - Change: {s['change']}", f"  - Feel: {s['feel']}", f"  - Check: {s['check']}"]
        out += [f"- Drill offered: {t['drill_focus']}", f"- Signed by: {t.get('reviewed_by') or '(nobody yet)'}",
                "- Verdict: OK / CHANGE / REMOVE", ""]
    return "\n".join(out)


def main() -> int:
    config, tips = load()
    sha = hashlib.sha256(b"".join(p.read_bytes() for p in sorted(TIPS.glob("*.yaml")))).hexdigest()
    if "--sheet" in sys.argv:
        SHEET.parent.mkdir(parents=True, exist_ok=True)
        SHEET.write_text(sheet(config, tips))
        print(f"wrote {SHEET.relative_to(ROOT.parent)}")
        return 0
    files = {SWIFT: swift(config, tips, sha), PY: python(config, tips, sha)}
    if "--check" in sys.argv:
        stale = [p for p, text in files.items() if not p.exists() or p.read_text() != text]
        for p in stale:
            print(f"stale: {p.relative_to(ROOT.parent)} (run make agent-tools)")
        return 1 if stale else 0
    for p, text in files.items():
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
        print(f"wrote {p.relative_to(ROOT.parent)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
