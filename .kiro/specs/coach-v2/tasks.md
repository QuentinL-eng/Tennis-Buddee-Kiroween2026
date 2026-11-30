# Coach v2: tasks

Status: APPROVED 2026-11-18 (whole plan). Tasks 1-11 done. Task 12 (training) running on the laptop.

Each task names the requirement and the test that proves it.

## Route A: level
- [x] 1. `agent/levels.yaml` and generator; `PlayerLevel` setting and a Settings > Coach picker (CQ-1, CQ-3). Proof: `AgentKitTests` level prompt; UI test sets the level.
- [x] 2. `TermGuard` and level in `PromptFormat` (CQ-2, CQ-3). Proof: `AgentKitTests`: `new` answer with a `pro` term is rejected.

## Route B: tips
- [x] 3. Tip file format, loader and generator; 12 draft tips for the patterns the data can show (CQ-4). Proof: pytest checks no digits, all three cues present, ids unique.
- [x] 4. `diagnose` tool and rules with config thresholds marked `assumed` (CQ-5, CQ-7). Proof: `CoachAppTests` with fixed shot sets for each pattern and one with no pattern.
- [x] 5. Engine uses the tip cue in pass 2 and in the fallback (CQ-4, CQ-8). Proof: `AgentKitTests` scripted model.
- [x] 6. Reviewer sheet export: a plain page of all tips for Quentin or a coach to sign (CQ-6). Proof: unsigned tips are absent from the app build.

## Route C: fine-tune
- [x] 7. ADR 0012: training method, versions, laptop setup, Modal rule. Proof: `make versions-check`.
- [x] 8. Laptop setup over SSH: Python env, PyTorch, PEFT, TRL, bitsandbytes, llama.cpp converter. Proof: a 20-step test run finishes and reports peak GPU memory.
- [x] 9. `agent/dataset/profiles.py` from `Smart Racket Data` and synthetic profiles (CQ-12). Proof: pytest: labels real vs synthetic; no digits leak.
- [x] 10. Dataset generator and splits (CQ-9, CQ-10). Proof: pytest: every chat passes both guards; splits disjoint; hash stable.
- [x] 11. Eval set to 150+ questions with dev and test split (CQ-14). Proof: base model baseline written to `runs/`.
- [ ] 12. Train LoRA on the laptop, compare to baseline on dev (CQ-11). Proof: CQ-15 table, trained vs base.
- [ ] 13. Merge, GGUF Q4_0, pin size and SHA-256, ADR; app downloads it (CQ-13). Proof: `make agent-eval` on the exported file; `ModelFile` check.
- [ ] 14. Run test split once; human check of 30 answers by a coach (CQ-15, CQ-16). Proof: results in `agent/eval/human/`.
- [ ] 15. Measure speed and memory on an iPhone 16. Proof: numbers in ADR.

## Gates
- After task 6: Quentin or a coach signs the tips. Without signed tips, task 10 uses them as `draft` for training only and the app still ships none.
- Before task 12: Quentin sees the baseline and the data sample.
- Before any Modal spend: Quentin approves.
