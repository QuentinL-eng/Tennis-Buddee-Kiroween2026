# Coach v2: design

Status: DRAFT. Requirements in `requirements.md`.

## Parts
| Part | Where | Job |
|---|---|---|
| `PlayerLevel` setting | `apple/App` settings store | `new`, `club`, `pro` |
| Level prompt + term lists | `agent/levels.yaml` -> generated Swift/Python | one source for words per level (CQ-3) |
| Tip library | `agent/tips/*.yaml` -> generated Swift/Python | the only source of advice (CQ-4) |
| `diagnose` tool | `agent/tools.yaml`, answered in `CoachTools` | rules over stored shots -> tip ids + facts (CQ-5) |
| `TermGuard` | `apple/AgentKit` | next to `NumberGuard`: refuses terms above the player's level |
| Dataset generator | `agent/dataset/` (Python) | profiles -> chats in the real prompt format (CQ-9, CQ-12) |
| Trainer | `agent/train/` | LoRA on the laptop, merge, GGUF export (CQ-11, CQ-13) |
| Eval | `agent/eval/` + `CoachEval` | tool accuracy, tip accuracy, term check, fallback rate |

## Flow of one question (changes in bold)
```
question + **level**
  -> pass 1: tool call (stroke_lab | last_shot | session_summary | compare_periods | make_drill | **diagnose**)
  -> code runs tool -> numbers as {placeholders}; **diagnose returns tip ids, tip text for the level**
  -> pass 2: model words the facts and **the chosen tip cue** at the level
  -> NumberGuard -> **TermGuard** -> one retry -> app-written fallback (uses the tip cue text as is)
```
The fallback now holds the tip cue, so even a failed model pass gives useful advice.

## Tip file (one per tip)
```yaml
id: tip.tip_hits
pattern: hits_toward_tip           # rule name from diagnose
stroke: [forehand, backhand]
cause: "Contact is late or the racket is too far from the body."
fix: "Let the ball come to you; turn the shoulders earlier."
cue: { new: "...", club: "...", pro: "..." }   # no digits, placeholders only
drill_focus: contact_height
reviewed_by: null                  # must be set before shipping (CQ-6)
reviewed_on: null
status: draft
```

## Diagnose rules (CQ-5)
Rules run over the same numbers StrokeLab already holds: sweet-spot share, along/across offset, spin, ball
speed trend, fade. Each rule has a threshold in config with unit and provenance (`assumed` until fitted from
real data). Thresholds start `assumed` and are labelled so.

## Training plan (route C)
1. Base: LFM2.5-1.2B-Instruct. Method: LoRA rank 16, 4-bit base (QLoRA), sequence 2048. Fits 8 GB.
2. Data: about 3,000 chats. Mix: 40% tool calls, 40% worded answers with tips, 10% no-pattern answers, 10%
   refusals and off-topic. Three levels evenly.
3. Loss only on the assistant turns (tool call and answer). The prompt is the exact `PromptFormat` output.
4. Run the base model on the dev set first for a baseline. Train. Compare. Keep only if it beats the baseline.
5. Merge, convert with llama.cpp `convert_hf_to_gguf.py`, quantize Q4_0. Q4_0 can lose accuracy, so eval runs on
   the exported GGUF, not on the trainer's weights.
6. If the laptop fails (memory or time over a day), ask Quentin before any Modal run. Estimate: one run is a few
   dollars, so $16 allows a few runs.

## Risks
| Risk | Handling |
|---|---|
| Tips are wrong | Reviewer gate (CQ-6, CQ-16). No tip ships as draft. |
| Model writes advice not in the tip | Pass 2 sees only the cue. Eval counts answers that add advice. |
| Fine-tune breaks tool picking | Dev eval compares with the base model every run. |
| Level words leak | `TermGuard` plus CQ-15 term check at 1.00. |
| Test split leaks into training | Splits by profile, hashed, test run once per release. |
| Too few real players | Real profiles are few. Synthetic ones are labelled. Human check covers the gap. |
| Q4_0 loses quality after merge | Eval on the exported GGUF. |

## Proof
| Test | Proves |
|---|---|
| `AgentKitTests` (new) | `TermGuard`, level prompt, tip pick in the engine with a scripted model |
| `agent/tests` (pytest) | dataset generator: every chat passes both guards; splits are disjoint and hash-stable |
| `make agent-eval MODEL=...` | CQ-15 table on the dev set; once on test |
| `agent/eval/human/` | CQ-16 |
