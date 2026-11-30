# Coach v3: from "what is wrong" to "how to fix it": requirements

Status: DRAFT, waiting for Quentin's approval. Builds on `.kiro/specs/coach-v2/` (levels, tips, `diagnose`, fine-tune).

Problem (Quentin, 2026-11-20): "Hit lower on the strings" says what is wrong but not how to change it. A player needs
three layers: (1) the biggest issue, (2) the exact change, (3) a movement they can actually do, tied to what the racket
measured.

## What the racket can and cannot see
The racket sits in the hand. It measures racket motion: swing speed, swing path, face angle, spin, ball speed, where on
the strings the ball hit. It does not see feet, hips or shoulders. So layer 3 has two honest parts: **measured** (what the
player's own swings show) and **coached** (vetted body and footwork steps). The app says which is which.

## Layer 1: the biggest issue
**CV-1 One main issue**
`diagnose` SHALL return one main tip first, ranked by a gap score: how far the player's number is past the tip's threshold,
divided by the threshold's width. Today's fixed priority breaks ties only.

## Layer 2: the exact change
**CV-2 Target**
EVERY tip SHALL name its target change as a rule in code: which stat, which direction, how much (for example "move
average contact 2 cm toward the middle", "raise sweet-spot rate to 60%"). The number comes from the player's data and the
tip's goal value, never from the model (principle 9).

**CV-3 Goal values are assumed until fitted**
Goal values live in the tip file with provenance. Until a coach confirms them they are labelled `assumed`.

## Layer 3: how to do it
**CV-4 Measured compare**
WHEN a stroke has at least 30 shots, THE APP SHALL compare the player's best fifth of shots with the worst fifth on the tip's
metric (for example closest to the middle against furthest) and report each measured gap among swing speed, swing path, face
angle and spin that is larger than its noise floor. A gap smaller than the noise floor is not reported.

**CV-5 Noise floors**
Each compared quantity has a noise floor in config with unit and provenance (principle 7). The compare says nothing
about a quantity whose gap is under its floor, and says "the racket data does not explain this one" when none is over.

**CV-6 Coached steps**
EVERY tip SHALL carry two or three coached steps in plain words, one set per level (new, club, pro): a body or footwork
change, a feel cue, and a check. Steps use no numbers except placeholders. Each step names what the player will notice.

**CV-7 Measured and coached are labelled**
THE ANSWER SHALL keep "your data shows" (measured) apart from "try this" (coached). A coached step SHALL NOT be worded as if
the racket measured it.

**CV-8 Level**
All three layers follow CQ-2: same facts at every level, words differ, no word above the level.

## Close the loop
**CV-9 Drill counts the tip's metric**
The drill made from a tip SHALL count the metric the tip is about (hits within a distance of the middle, sweet-spot hits,
swing path in a range), shown during the drill.

**CV-10 Next session says if it worked**
WHEN the player has a session after a tip was given, THE COACH SHALL report the tip's metric before and after, in code-made
numbers, and say "better", "worse" or "about the same" only from those numbers.

## Proof
**CV-11 Review**
The new target rules and coached steps SHALL carry `reviewed_by` and `reviewed_on` like tips (CQ-6) and ship only signed.

**CV-12 Eval**
`agent/eval` SHALL grow cases for layers 2 and 3. Pass bars, on the same dev and test rule as CQ-15:

| Measure | Bar |
|---|---|
| Answer holds the target change from the tool | at least 0.90 |
| Answer holds the coached steps and does not invent others | at least 0.85 |
| Measured gaps in answers match the tool's gaps | 1.00 |
| Coach rating for "could I do this?" (30 answers, 1 to 5) | mean at least 4 |

## Not in this phase
Video, body sensors, a second wearable, new racket firmware.
