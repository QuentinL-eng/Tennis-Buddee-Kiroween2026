# Coach v3: tasks

Status: APPROVED 2026-11-22. Tasks 1-11 done. Task 12 (training v3) running on the laptop.

## Layer 1 and 2
- [x] 1. Gap score ranking in `Diagnose.swift` and `diagnose.py`, shared vectors (CV-1). Proof: `agent/tests` and `AgentKitTests` run the same cases.
- [x] 2. `target` in the tip schema, generator checks, targets for all 12 tips as `assumed` (CV-2, CV-3). Proof: pytest refuses a tip with no target or a bad stat.
- [x] 3. `diagnose` returns the target change with code-made numbers (CV-2). Proof: golden cases in `golden_tools.json` match in Python and Swift.

## Layer 3
- [x] 4. Add face angle and swing path to `StrokeLab.Shot` and the stores (CV-4). Proof: `StrokeLabTests`.
- [x] 5. Best-vs-worst compare with noise floors in config (CV-4, CV-5). Proof: `CoachAppTests` with fixed shot sets: a real gap, a noise gap, too few shots, no explanation.
- [x] 6. Coached steps: schema, generator checks, 2 to 3 steps per level for each of the 12 tips (CV-6). Proof: pytest; the review sheet lists them.
- [x] 7. Engine and prompts keep measured and coached apart (CV-7, CV-8). Proof: `AgentKitTests`, golden prompts.

## Loop
- [x] 8. Drill counts the tip's metric and shows it (CV-9). Proof: `CoachAppTests.drillCountsTipMetric`.
- [x] 9. Tip history in SwiftData; next-session report with code-made before and after (CV-10). Proof: `CoachAppTests` with two sessions.
- [x] 10. UI: "Work on this next" card shows issue, change and the steps; Make drill uses them (CV-8). Proof: `TapEverythingTests`.

## Model
- [x] 11. Dataset v2: target, measured gaps, coached steps in every `diagnose` chat; eval cases for CV-12 (CV-12). Proof: pytest; splits.json refreshed.
- [ ] 12. Train LoRA v3 on the laptop, merge, export Q4_0, eval dev against the v2 model (CV-12). Proof: table in ADR 0012.
- [ ] 13. Review sheet v2 with targets and steps; a coach signs (CV-11). Gate: nothing unsigned ships.
- [ ] 14. Test split once, 30-answer human check, iPhone 16 speed and memory (CV-12). Proof: `agent/eval/human/`, ADR numbers.

## Gates
- Before task 6: who writes or reviews the coached steps. I write drafts from general coaching knowledge; a coach must sign.
- Before task 12: laptop and the v2 run results are known.
- Before any Modal spend: Quentin approves.
