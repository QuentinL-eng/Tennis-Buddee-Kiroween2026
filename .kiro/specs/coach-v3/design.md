# Coach v3: design

Status: DRAFT. Requirements in `requirements.md`.

## What one answer holds
```
diagnose(stroke) result
  tip            tip.hits_toward_tip                    (layer 1, CV-1)
  target         "move contact {target_cm} toward the middle"   (layer 2, CV-2; number from code)
  measured       "on your best swings, path is {gap_path} steeper"  (layer 3 measured, CV-4)
  coached[]      "Take a small step back before the ball bounces."  (layer 3 coached, CV-6)
  drill          counts hits within {target_cm} of the middle       (CV-9)
```
The model gets these as labelled facts and words them. It may not add steps (the eval counts invented ones).

## Tip file grows
```yaml
id: tip.hits_toward_tip
target: { stat: along_signed_cm, direction: toward_zero, goal: 0.5, unit: cm, provenance: assumed }
measure: { metric: along_abs, compare: [swing_speed, swing_path, face_angle, spin] }   # what "best vs worst" is judged on
coached:
  new:  [ {step: "...", notice: "..."}, ... ]
  club: [ ... ]
  pro:  [ ... ]
reviewed_by: null
```
`gen_tips.py` checks: 2 to 3 steps per level, no digits or number words, only known placeholders, level words, each step has a
`notice`, target stat exists.

## Code parts
| Part | Where | Job |
|---|---|---|
| Gap score and ranking | `Diagnose.swift`, `diagnose.py` | CV-1; shared vectors in `agent/tips/vectors.json` |
| `Target` | tool result | change size from the player's number and the goal (CV-2) |
| `BestWorst` compare | `apple/App/Sources/Model` (pure function) | best and worst fifth on the metric; gaps over noise floors (CV-4, CV-5) |
| Shot fields | `StrokeLab.Shot` | add face angle, swing path (already sent by the racket, `protocol/racket.proto.yaml`) |
| Noise floors | `agent/tips/config.yaml` | per quantity, unit, provenance (principle 7) |
| Tip history | SwiftData: tip id, date, metric value | CV-10 |
| Drill metric | `DrillLibrary` + `SessionStore` | CV-9 |

## Noise floors
Start `assumed`, then fit from the recorded sessions: per quantity, the spread of the same player's repeated swings in a session.
A gap under one spread is noise. Until fitted, the app uses wide floors, so it says less rather than something false.

## Flow of one answer
```
question -> diagnose tool -> code: rank tips (gap score), target, best-vs-worst, coached steps for the level
         -> model words: issue, target, "your data shows ...", "try this ..."   (placeholders only)
         -> NumberGuard -> TermGuard -> label check -> one retry -> app-written answer (same labelled text)
```

## Training
New dataset version: every `diagnose` chat carries target, measured gaps and coached steps; the answer reproduces them in the
level's words. New eval cases. One more LoRA run on the laptop (about 2.3 h), compared with the v2 model on the same dev set.
Modal stays unused unless the laptop fails.

## Risks
| Risk | Handling |
|---|---|
| Measured gap is noise or confounded | floors, 30-shot minimum, wide floors until fitted; say "not explained" |
| Coached steps are wrong or unsafe | signed by a coach before shipping; no step needs a new movement the player cannot try safely |
| Model adds its own steps | pass 2 sees only these steps; eval counts extras |
| Racket data cannot see the cause | the answer says so (CV-7) |
| Players think measured = proven | wording: "your data shows", never "this will fix it" |

## Proof
| Test | Proves |
|---|---|
| `agent/tests` | tip schema (steps per level, notices, targets); gap score vectors; shared golden cases |
| `CoachAppTests` | best-vs-worst on fixed shot sets: reports gaps above floors only; "not explained" case |
| `AgentKitTests` | engine keeps measured and coached apart; invented step refused in eval harness |
| `make agent-eval` | CV-12 table, dev while tuning, test once |
| Human check | 30 answers, "could I do this?" |
