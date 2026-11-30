"""The exact prompts the phone sends the model, for training chats.

Mirrors apple/AgentKit (PromptFormat, CoachEngine, TermGuard.prompt). A training chat must look byte for byte like what
the app sends at run time, so `agent/dataset/golden_prompts.json` holds cases that this module writes and the app's
AgentKitTests replay through the real CoachEngine with a recording model.
"""

from __future__ import annotations

import json

import tb_agent_levels as levels
import tb_agent_tools as tools

BOS = "<|startoftext|>"
END = "<|im_end|>"
CALL_START = "<|tool_call_start|>"
CALL_END = "<|tool_call_end|>"

SYSTEM = (
    "You are the Tennis Buddee coach. You help a club tennis player improve, using data from their smart racket.\n"
    "Always call exactly one tool before you answer. Choose it by what the player asks:\n"
    "- how a stroke is going, where they hit the strings, or the sweet spot: stroke_lab\n"
    "- their last or latest shot: last_shot\n"
    "- a session or today's practice: session_summary\n"
    "- whether they are getting better or improving: compare_periods\n"
    "- a drill, practice or exercise: make_drill\n"
    "- what to work on, what they do wrong, tips or advice to improve: diagnose"
)

WRITE = (
    "Now answer the player in two or three short, friendly sentences, using only the facts above.\n"
    "Do not say better, worse or improving unless a fact says so.\n"
    "Write each number as its placeholder in curly braces, copied exactly."
)


WRITE_ADVICE = (
    "Now answer the player using only the facts above.\n"
    "Say the main issue first, then the target. If the facts show what the data measured, say it next, starting "
    "\"Your data shows\". Then give the steps to try, starting \"Try this\". If the facts show progress, say it last.\n"
    "Keep the steps as given: do not add or drop any.\n"
    "Write each number as its placeholder in curly braces, copied exactly."
)


def tools_json() -> str:
    return "[" + ", ".join(json.dumps(s, separators=(",", ":"), ensure_ascii=True) for s in tools.SCHEMAS) + "]"


def term_prompt(level: str) -> str:
    spec = levels.LEVELS[level]
    p = f"Player level: {spec['label']}. {spec['style']}"
    banned = [t for t in levels.TERMS if levels.ORDER.index(t["from"]) > levels.ORDER.index(level)]
    if banned:
        p += " Never use these words; say the plain wording instead: "
        p += "; ".join(f"\"{t['term']}\" means \"{t['plain']}\"" for t in banned) + "."
    return p


def system_prompt(level: str) -> str:
    return SYSTEM + "\n" + term_prompt(level)


def render(messages: list[tuple[str, str]], with_tools: bool) -> str:
    """messages are (role, content); a leading system message carries the tools list when `with_tools`."""
    out = BOS
    rest = list(messages)
    system = ""
    if rest and rest[0][0] == "system":
        system, rest = rest[0][1], rest[1:]
    if with_tools:
        system += ("\n" if system else "") + "List of tools: " + tools_json()
    if system:
        out += f"<|im_start|>system\n{system}{END}\n"
    for role, content in rest:
        out += f"<|im_start|>{role}\n{content}{END}\n"
    return out + "<|im_start|>assistant\n"


def call_text(name: str, args: dict[str, str]) -> str:
    inner = ", ".join(f"{k}='{v}'" for k, v in args.items())
    return f"{CALL_START}[{name}({inner})]{CALL_END}"


def for_model(tool: str, numbers: dict, words: dict) -> str:
    """ToolResult.forModel: one labelled line per fact, numbers as {placeholders}."""
    about = tools.FACTS[tool]
    lines = []
    for k in sorted(about):
        if k in numbers:
            lines.append(f"- {about[k]}: {{{k}}}")
        elif k in words:
            lines.append(f"- {about[k]}: {words[k]}")
    lines += [f"- {k.replace('_', ' ')}: {words[k]}" for k in sorted(words) if k not in about]
    return "\n".join(lines) if lines else "No data yet."


def write_prompt(tool: str, numbers: dict, advice: bool = False) -> str:
    p = WRITE_ADVICE if advice else WRITE
    for k, about in tools.FACTS[tool].items():  # schema order, first number fact
        if k in numbers:
            p += f" For example: \"{about} is {{{k}}}\"."
            break
    return p + (" Never write digits or number words yourself." if advice
                else " Never write digits or number words yourself. End with one clear thing to try.")


def pass1(level: str, question: str, history: list[tuple[str, str]] | None = None) -> str:
    msgs = [("system", system_prompt(level))] + list((history or [])[-4:]) + [("user", question)]
    return render(msgs, with_tools=True)


def pass2(level: str, question: str, tool: str, args: dict, numbers: dict, words: dict,
          history: list[tuple[str, str]] | None = None) -> str:
    msgs = [("system", system_prompt(level))] + list((history or [])[-4:]) + [
        ("user", question), ("assistant", call_text(tool, args)),
        ("tool", for_model(tool, numbers, words)), ("user", write_prompt(tool, numbers, "advice" in words))]
    return render(msgs, with_tools=False)
