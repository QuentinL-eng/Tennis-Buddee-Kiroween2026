# Coach (Phase 3): tasks

Approved 2026-11-18.

- [x] 1. ADR 0011: model, file, SHA-256, licence, runtime pin. Proof: local download matches the pinned hash.
- [x] 2. `agent/tools.yaml` + generator + `make agent-tools-check` (CO-3).
- [x] 3. AgentKit: prompt format, call parser, number guard, drills, engine, server runtime. Proof: `AgentKitTests` (CO-2, CO-4).
- [x] 4. `AgentKitLlama` on llama.cpp b12500. Proof: `make agent-eval` loads and answers on the Mac (CO-1).
- [x] 5. App: CoachTools, CoachStore with download + SHA check, CoachView, Settings > Coach (CO-5, CO-7). Proof: `CoachAppTests`.
- [x] 6. Coach buttons on Home, Live, shot detail, Insights ask bar and "Make drill" (CO-6). Proof: `testCoachButtons`.
- [x] 7. Drill sessions in Live with progress (CO-8). Proof: `CoachAppTests.drillCountsMatchingHits`.
- [x] 8. Eval set and harness (CO-9). Result 2026-11-18: call accuracy 0.95, fallback 0.10, PASS.
- [ ] 9. On Quentin's iPhone: download the model in the app, ask the five suggestions, note speed and memory.
