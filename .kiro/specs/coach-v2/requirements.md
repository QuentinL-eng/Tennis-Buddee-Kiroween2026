# Coach v2: requirements

Status: DRAFT, waiting for Quentin's approval. Builds on `.kiro/specs/coach/` and ADR 0011.

Goal: the coach acts like a personal tennis trainer. It is accurate, its advice is useful, and a beginner and a
seasoned player can both understand it. Route A (level + prompt), B (vetted tip library), C (LoRA fine-tune).

## What the data is
`Smart Racket Data` holds raw sensor files (`.tbrec`, CSV, audio, video). It has no coaching text and the model
never reads it. It is used only to build realistic player profiles for training chats (CQ-12).

## Level (route A)
**CQ-1 Player level**
THE APP SHALL have one setting, Player level: `new`, `club`, `pro`. It is stored in the typed settings store and
passed to the coach with every question. Default `club`.

**CQ-2 Level changes the words, not the facts**
THE COACH SHALL give the same facts and the same tip at every level. `new` uses plain words and no jargon;
`club` uses common tennis words; `pro` uses technical words and short sentences. Code owns the jargon list per
level (CQ-3).

**CQ-3 Word list per level**
`agent/` SHALL hold one list of terms per level with a plain-word swap (for example "sweet spot" is "the middle
of the strings" at `new`). The number guard and the term check SHALL reject `new` answers that use a `pro` term.

## Accurate advice (route B)
**CQ-4 Tip library**
THE COACH SHALL give advice only from a fixed tip library in `agent/tips/`, one file per tip: the pattern it
answers, the cause, the fix, one cue for each level, and a drill focus. The model picks the tip (by tool) and
words it. It SHALL NOT invent advice.

**CQ-5 Pattern detection in code**
A new tool `diagnose(stroke)` SHALL find patterns from stored shots by rules in code (for example hits land
toward the tip, spin is low, swing speed drops late, many shots near the frame) and return the matching tip ids
with the facts behind them. Thresholds live in `core/config.h` style config with unit and provenance (principle 7).

**CQ-6 Tip review**
EVERY tip SHALL carry `reviewed_by` and `reviewed_on`. The app SHALL ship only tips with a reviewer. Until a
reviewer signs, a tip is `draft` and is not shipped.

**CQ-7 No advice without a cause**
WHEN `diagnose` finds no pattern, THE COACH SHALL say so in plain words and offer a drill or more shots. It SHALL
NOT make up a problem.

**CQ-8 Numbers stay out of the model**
All of CO-2 still holds. Tip text uses placeholders for any number.

## Fine-tune (route C)
**CQ-9 Training data**
THE REPO SHALL hold a dataset generator (`agent/dataset/`) that builds chats in the real prompt format: question,
tool call, tool facts as placeholders, answer, at all three levels. Facts come from player profiles (CQ-12); words
come from the tip library and written templates, or from a bigger open model run on the laptop and then filtered
by the number guard and the term check. No cloud model writes training data unless Quentin says so.

**CQ-10 Fixed splits**
Train, dev and test splits SHALL be fixed by player profile before any tuning, hashed, and written to
`agent/dataset/splits.json`. The test split is run once per release (principle 10).

**CQ-11 Training runs on the laptop**
Fine-tuning SHALL be LoRA (4-bit base) on the RTX 4070 laptop over SSH. Output stays in gitignored `runs/`.
Modal credits SHALL NOT be used unless a laptop run fails for memory or time, and Quentin approves first.

**CQ-12 Player profiles**
`agent/dataset/profiles.py` SHALL turn the real recordings into per-player shot summaries (stroke mix, hit
spot, ball speed, spin, fade). Random profiles fill gaps and are labelled `synthetic`. Real ones are labelled
with their source folder (principle: honest data).

**CQ-13 Export**
THE TRAINED MODEL SHALL be merged, converted to GGUF Q4_0 and checked by `ModelFile` (size and SHA-256 pinned in
a new ADR). The app downloads it the same way as the base model (CO-7).

## Proof
**CQ-14 Eval set**
`agent/eval/` SHALL grow to at least 150 questions across all five tools plus `diagnose`, three levels, and
follow-up questions, with expected tool calls and expected tip ids. Dev questions are used for tuning. Test
questions are held out (CQ-10).

**CQ-15 Pass bars (the model must beat the base model on the same set)**
| Measure | Bar |
|---|---|
| Right tool and arguments | at least 0.90 |
| App-written fallback | at most 0.10 |
| Right tip id on `diagnose` questions | at least 0.85 |
| Level term check (no `pro` term at `new`) | 1.00 |
| Digits outside placeholders | 0 shipped |
| Answer time on iPhone 16 | to be measured, reported |

**CQ-16 Human check of advice**
A tennis coach (named by Quentin) SHALL rate 30 answers from the test split, 10 per level, for accuracy and
clarity on a 1 to 5 scale. Mean at least 4 for accuracy. This result is stored in `agent/eval/human/`.

## Not in this phase
Voice, cloud models, Modal training (unless CQ-11 triggers), video analysis, new sensors.
