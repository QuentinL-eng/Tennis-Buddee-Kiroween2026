# Coach (Phase 3): requirements

Approved by Quentin on 2026-11-18. Model facts in ADR 0011.

A local AI coach in the iPhone/Mac app. It answers questions about the player's shots and makes drills. It runs on
the phone. No cloud model, no cloud fallback.

## Rules
**CO-1 Local only**
THE COACH SHALL run its model on the device (llama.cpp, GGUF) or on a local OpenAI-compatible server
(Lemonade, `llama-server`) the user points it at. It SHALL make no other network call.

**CO-2 No numbers from the model**
THE MODEL SHALL never produce a number the user sees. Numbers come from tools as named placeholders (`{ball_mph}`)
that code fills in. Any digit in model text outside a placeholder SHALL be rejected and the answer retried once,
then replaced by a tool-only answer (principle 9).

**CO-3 Tools, one schema source**
THE COACH SHALL reach data only through tools defined once in `agent/tools.yaml` and generated for Swift
(`apple/AgentKit`) and Python (`agent/`). First tools: `stroke_lab(stroke)`, `last_shot()`, `session_summary(id)`,
`compare_periods(stroke, days)`, `make_drill(focus)`.

**CO-4 Drills from rules**
`make_drill` SHALL pick drills from a fixed drill library in code (target, rep count, rest), keyed by the focus.
The model only chooses the focus and writes the short wording.

## App
**CO-5 Coach screen**
A Coach screen (opened from Home and the buttons below) SHALL show a chat with the player's question, the coach's
answer and any tool cards (a stat card, a drill card with Start).

**CO-6 Coach buttons**
THE APP SHALL show: "Ask coach about your <stroke>" on Insights; "Make drill" on each Insights tip; "Ask coach"
on Live's last shot and on shot detail; a coach entry on Home. Each opens CO-5 with a ready question.

**CO-7 Model download**
WHEN the model is not on the device, THE APP SHALL offer to download it (size shown), keep it in Application
Support, and check its SHA-256. Until then coach buttons open the download screen, never a dead button.

**CO-8 Drill sessions**
A drill card's Start SHALL open Live with the drill's target shown and count reps toward it.

## Proof
**CO-9 Eval harness**
`agent/eval` SHALL hold questions with expected tool calls; `make agent-eval` runs them on the Mac with the same
GGUF and reports tool-call accuracy and digit rejections. Pass bar to be set in the design.

## Not in this phase
Fine-tuning (LoRA), voice in and out, Watch, Glasses.
