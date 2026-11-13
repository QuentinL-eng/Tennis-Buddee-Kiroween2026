# Kiro workflow: tasks

Each task: proof passes, commit only its files, push to `origin kiro-workflow`. Firmware code is not touched.

- [x] 1. Spec, evidence files and branch. _KW-21, KW-22._ Proof: `kiro_check.py` sees the spec's three files; branch
  `kiro-workflow` on origin. Creates `docs/kiro/{USAGE,hook-log,pbt-findings,powers}.md`, `.kiro/state/` ignored.
- [x] 2. Steering split and file references. _KW-15, KW-16._ Proof: `tools/kiro/kiro_check.py` (front matter,
  inclusion modes, every `#[[file:...]]` resolves) + its tests incl. Property 3; wired into `make ci`.
- [x] 3. Hooks: convert the three IDE 0.x hooks; add golden guard + intent. _KW-6, KW-10._ Proof: pytest of
  `golden_guard.py` incl. Property 1; `kiro_check.py` validates every hook JSON against the v1 schema.
- [x] 4. Hooks: Stop (test, commit staged, push) and firmware save. _KW-7, KW-8._ Proof: pytest of `stop_hook.py`
  on a temp git repo with a bare remote (module mapping, failing test blocks commit, nothing staged = no commit,
  Property 2); task 5 onward are committed by this hook.
- [x] 5. Bench run (manual steering `bench-run.md`). _KW-9._ Proof: `kiro_check.py` passes; dry walk recorded.
- [ ] 6. Custom agents. _KW-1 to KW-5._ Proof: `kiro-cli agent validate` for each; one CLI run each saved under
  `docs/kiro/evidence/` (needs `kiro-cli login`).
- [ ] 7. racket-mcp server + mcp.json. _KW-12 to KW-14._ Proof: pytest with a fake runner and an in-process MCP
  client; `racket_status` and `read_crash_log` against the real racket over USB; BLE tools run once by the user.
- [x] 8. Mark properties in every spec's design. _KW-17._ Proof: `kiro_check.py` checks each property names
  requirement IDs that exist.
- [ ] 9. Hypothesis: config ranges and orientation unit quaternion (core binding). _KW-18._ Proof: `make pbt`.
- [ ] 10. Hypothesis: ring buffer and sampling indices and gap counts (firmware host cffi build). _KW-18._ Proof:
  `make pbt`.
- [ ] 11. Hypothesis: stateful exactly-once over backlog + link_sm with disconnects and reboots. _KW-18, KW-19._
  Proof: `make pbt`; any finding written to `pbt-findings.md`.
- [ ] 12. Powers survey and installs. _KW-20._ Proof: `docs/kiro/powers.md` lists available powers, verdicts and
  installs; account-needing ones asked first.
- [ ] 13. USAGE.md final pass with counted comparison against the old repo. _KW-21._ Proof: every number in the
  comparison table comes from a command recorded beside it.
