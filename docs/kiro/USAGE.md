# How this project uses Kiro

Evidence log for the kiro-workflow spec (`.kiro/specs/kiro-workflow/`). One section per feature: what was set up,
why, and one concrete moment it changed the result. Kept current task by task; the judge-facing write-up is written
from it. Formats were checked against [Kiro's docs](https://kiro.dev/docs/) on 2026-11-12 (IDE 1.0 / CLI V3; the
installed CLI is 3.0.0).

## Specs
Set up: five specs (`foundations`, `protocol`, `core`, `firmware`, `kiro-workflow`), each requirements (EARS, with
IDs) -> design -> tasks, every task naming its requirement IDs and its proof.
Why: the old project grew by prompting; the rebuild had to keep one implementation per algorithm across C, Swift,
Python and WASM, which only works if the contract is written first.
Moment: _filled in as tasks land._

## Steering
Set up: four `always` files (principles, product, structure, tech); three `fileMatch` files that load only with
their folders (`core.md` on `core/**`, `replay/**`, `fixtures/**`; `firmware.md` on `firmware/**`; `protocol.md` on
`protocol/**`), each also matching its spec folder; one `manual` file, `hardware-facts.md` (`#hardware-facts`), that
holds no facts itself, only `#[[file:...]]` references to `config.h`, `platformio.ini`, `partitions.csv` and ADRs.
`tools/kiro/kiro_check.py` (in `make tools-test`) checks front matter and resolves every reference; `--tracked` also
requires each referenced file to be committed, so the branch never points at a file it lacks.
Why: `tech.md` carried a copy of the pin table. The build prompt's mic pins (D6/D7/D10) were wrong for this PCB; the
real pins came from disassembling the old firmware and went into `config.h`. A copied table would have kept the wrong
value alive in every prompt. Now the only copy is `config.h`, with provenance per line.
Moment: the split moved firmware rules out of every prompt: always-on steering went from 11,329 to 10,698 bytes
while 5,535 bytes of package rules now load only when their files are in play (measured with `wc -c` on HEAD vs the
working tree).

## Hooks
Set up: v1 JSON hooks in `.kiro/hooks/` with PascalCase triggers. Every deterministic step is a `command` action
that runs a script in `tools/kiro/` (unit-tested in `tools/kiro/tests/`); `agent` actions only where judgement is
needed. `kiro_check.py` validates every hook file against the v1 schema (trigger names, matcher regex, action fields,
that each script it runs exists).
- `golden-guard.json`: `UserPromptSubmit` / `PreTaskExec` record whether the prompt or task says "update goldens";
  `PreToolUse` on write and shell tools exits 2 (Kiro blocks the call, the reason goes to the agent) when a call
  would change a `*.golden.txt`; a `PostFileSave` backstop catches IDE builds that send an empty `tool_input`.
- `core-protocol-tests.json`, `protocol-schema-drift.json`, `new-file-dependency-check.json`: the Phase 0 hooks,
  converted. Saves under `core/` or `protocol/` run that module's tests as commands, not as a request to the agent.
- `firmware-host-tests.json`: `PostFileSave` on `firmware/` runs `make firmware-test` (bench and PBT files map to
  their own suites through `tools/kiro/modules.py`).
- `stop-test-commit.json`: `Stop` runs `stop_hook.py`: tests for files staged or changed this turn; if they pass,
  it commits only the staged files and pushes the branch. It never runs `git add` and never pushes `main`/`master`,
  so the uncommitted Phase 1 work in the same tree never leaks into a kiro-workflow commit. From task 4 on, every
  task in this spec was committed by this hook.
- Bench run: `.kiro/steering/bench-run.md` (manual steering, `/bench-run`). IDE 1.0 has no new Manual hooks; the
  docs name a manual steering file as the replacement. It loads `firmware/bench/DEMO.md` by reference, so the
  checklist and the procedure cannot drift apart. Dry walk: `docs/kiro/evidence/bench-run-dry-walk.md`.
Why: golden replay logs are the C/Python/Swift/WASM contract. An agent that "fixes" a failing replay by
regenerating the golden hides the bug it should find.
Moment: the first run of `kiro_check.py` failed on all three Phase 0 hooks: they were `.kiro.hook` files in the
IDE 0.x format, which IDE 1.x loads as inert legacy files (measured in the
[AWS Labs hook payload reference](https://awslabs.github.io/aidlc-workflows/reference/kiro-ide-hook-payload/)).
So "tests run on save" through Phase 1 had in fact been tests run by hand. The checker now fails CI on any
`.kiro.hook` file.

## Custom agents
Set up: three Markdown agents in `.kiro/agents/` (front matter for config, body for the system prompt):
- `firmware-reviewer`: tools `read` + `shell`, with shell allowed only for `git diff/log/show/status` and `wc`, and
  `fs_write` denied. It checks five rules from `principles.md` and answers `PASS` or `CHANGES REQUESTED (n)`.
- `fixture-curator`: read-only. It runs `tools/fixtures_check.py`, then checks hashes, rotations and the legacy
  gyro ×0.5 rule. Firmware 1.5/1.6 read the gyro 2× high, so each such fixture needs exactly one ×0.5 correction
  with a proof.
- `eval-runner`: `read` only. It is a stub until the Phase 3 harness exists, and refuses to report any score.
`kiro_check.py` validates them offline against the documented fields, selectors and capabilities.
`kiro-cli agent validate` needs a login. `tools/kiro/run_agents.sh` runs each agent once and saves the run to
`docs/kiro/evidence/agent-<name>.md`.
Why: a read-only reviewer can't "fix" what it finds, so its report is a check, not a second author. The
stub eval-runner exists now so that "coach accuracy" can't appear in the write-up before an eval does.
Moment: _after the first recorded run._

## MCP
Set up: `tools/racket_mcp/` is a uv project on the MCP Python SDK 2.3.0 (`MCPServer`). It exposes
`racket_status`, `read_crash_log` (USB console), `capture_hits(seconds)` and `run_exactly_once(swing_seconds)`
(Bluetooth, via the bench scripts as subprocesses, since `tools/` may import no package).
`.kiro/settings/mcp.json` registers:
- `racket`: streamable HTTP on `127.0.0.1:8765`, which the user starts in a Terminal that has Bluetooth.
- `racket-usb`: stdio, with the BLE tools off.
- `github`: the GitHub remote server, token only as `${GITHUB_PERSONAL_ACCESS_TOKEN}`, disabled until set.
`kiro_check.py` refuses literal secrets and non-loopback plain HTTP.
Why: during Phase 1 every hardware check was a round trip. The agent wrote a command, the user ran it in
Terminal, then pasted the output back. The agent could read USB but never see a hit. With racket-mcp the agent calls
the racket directly and reads its own evidence.
Notes from the docs check: SDK 2.x renamed `FastMCP` to `MCPServer` (v1 code fails to import), and over HTTP the tool
result comes back as text content rather than structured content; the tests cover both.
Moment: _after the first BLE session through the server._

## Property-based tests
Set up: every spec's `design.md` has a "Correctness properties" section in Kiro's form: `### Property N`, a *for
any* statement, `**Validates: Requirements X-n**`, and a `Test:` line naming the test, or "not yet". `kiro_check.py`
refuses a property that validates an ID no `requirements.md` defines, or that has no Test line. 19 properties
across 5 specs: core 5, firmware 6, protocol 3, foundations 2, kiro-workflow 3 (counted with
`grep -c '^### Property' .kiro/specs/*/design.md`). Before this, the only property tests were the three protocol
round-trip tests from Phase 0.
Why: the requirements were already EARS. Marking which ones say "for any" separates "we tried three examples" from
"this must hold for every input". The "not yet" lines keep the gaps visible instead of implied.

Core (task 9): `core/bindings/python/tests/test_properties.py` checks five properties through the cffi binding:
unit quaternion; matrix accepted iff rotation; every `config.h` constant in range for its unit; pack error ≤ half a
count; impacts at least the refractory length apart. Profiles: `ci` (150 examples, derandomized) and `explore`
(`HYPOTHESIS_PROFILE=explore`, 3,000).
Moment: the first refractory property passed, but `--hypothesis-show-statistics` showed 89% of examples produced
no impact and 1% produced two. It was nearly vacuous. The generator was rewritten to build swing + step + mic bursts
spaced around the refractory length; now 64% of examples have two or more impacts. Each property now reports an
`event()` so a vacuous pass shows up in the statistics. The config property also caught a wrong assumption of
ours, not the code's: `SHOT_FLAT_SPIN_RADS` (62.8 rad/s) is above the gyro's full scale because it is ball spin from
brush speed, not racket rotation. The rule now names ball rates explicitly.

Firmware (task 10): `firmware/host/pbt/` compiles the real `ringbuf.c`, `sampling.c`, `backlog.c`, `link_sm.c`
(unchanged) plus a small C shim into a test-only cffi extension. The sampling property drives `sampling.c` with a
model of the real IMU FIFO: 511 words, at most 96 words per read, any word order, read stalls, OVR_LATCHED. Each
word carries its true slot number, so every pushed index is checked against the truth.
Moment: the first run found a real bug in under 3 seconds, which the Phase 1 unit tests had passed. After a FIFO
overrun with a full FIFO, `sampling_feed` places the 96 words it read as the newest samples, though they are the
oldest. Every later index, and every timestamp, then jumps about 139 ms ahead and stays there. Shrunk
counterexample: 175 ms of samples and one 167 ms stall. The unit test for overruns feeds the whole FIFO in one read,
the only case where the estimate is right. Recorded as open in `docs/kiro/pbt-findings.md` (firmware code is frozen
for this workstream); the property is `xfail(strict=True)`, so the fix will be noticed.
Moment (2026-11-13, the fix): `lsm_fifo_read` now returns the FIFO level and the batch is placed by it. The xfail
mark was removed with the fix, and the property passes at 150 examples (`make pbt`) and at 3,000
(`HYPOTHESIS_PROFILE=explore`). Its generator also drops words inside the overflowed FIFO, which makes the level a
slot short; the first word's slot counter is used to correct a placement that is one slot off.
Moment (2026-11-13): the FIFO model was extended with an IMU re-initialisation (FIFO emptied, slot counter starting
over), for a bug seen by reading the code: a re-init left a hole in the sample stream that was never counted. The
new property fails when the fix is stubbed out (178 samples with the wrong index, 0 gaps) and passes with it
(`pbt-findings.md` #4). Its `event()` shows 63% of the 150 examples have at least one restart with samples after it.

Exactly-once (task 11): a Hypothesis `RuleBasedStateMachine` drives the real `backlog.c` + `link_sm.c` over the strict
fake flash. Its rules are hits, link up/down, partial delivery, lost acks, chunk re-requests, clock steps, planned
reboots and power cuts after a random number of flash bytes. A model of the bench client reassembles and acks.
Invariants after every step: nothing created is lost unless the design allows it (RAM-only records at a power cut),
nothing is accepted as acked twice or sent after its ack, and every re-sent copy is byte-identical. It holds:
150 runs in CI and 1,500 in explore (5,556 acks, 2,868 reboots, 97 runs with a re-sent copy).
Moment: the corrupt-record property found two real bugs, and an exhaustive sweep of all 160 header bits of one
record measured them. Header bits are outside the CRC: 31 of them drop the record without counting it, and any of
the 32 `shot_id` bits stops *all* shot delivery. The racket then re-sends a shot whose summary and chunks carry
different ids, forever (`pbt-findings.md` #2, #3, open). Two failures were the test's own fault and were fixed: a
placeholder that counted queued-before-ack messages as re-sends, and a storage model that forgot the
one-page-per-write rule. The statistics also showed the first CI profile never produced a re-sent copy; reboots
were crowding out everything else, so they now need some running first.
Moment (2026-11-13, the fix): going through the flags values for the fix showed the proposed fix in the findings
table was not enough. "Treat unknown flags as corrupt" still left one silent bit: COMPLETE (0xFC) and ACKED (0xF8) differed by
one bit, so that flip acked a record nobody had received. The record format went to version 2: ACKED is 0xF0, the
CRC covers seq, shot id and length, and an unrecognised flags value is decided by the CRC. The same 160-bit sweep is
now a unit test: 7 flips still deliver the record intact, 153 are counted, none is silent. Both xfail marks are
removed and `make pbt` passes with no expected failures.

## Powers
Set up: surveyed all 158 powers in the registry and read each candidate's `mcp.json` before deciding
(`docs/kiro/powers.md`). Installed `context7`: current docs for the pinned libraries, a remote MCP with no key,
sending doc queries only. Four more fit but wait on the user: Supabase hosted (account), Supabase local (Docker),
markdownlint (unpinned `npx ...@latest`), ggshield (account). Each has its reason written down.
Why: powers load tools only when a task mentions their keywords. That keeps context small, which matters in a repo
whose steering, specs and properties are already a lot of text.
Moment: Context7's index for the MCP Python SDK lists v2.3.0. That release renamed `FastMCP` to `MCPServer`, which
task 7 found only by a failed import. With the power installed first, that would have been a doc lookup.

## Spec-driven vs vibe-coded
Baseline: `github.com/QuentinL-eng/Tennis-Buddy-Smart-Racket` at commit `cc8c238` (2026-11-11), built by prompting
without specs. Counted 2026-11-13 on a clone of it, with the rebuild's working tree as it stood that day. (The first
count, on 2026-11-12, used the older local snapshot `Tennis-Buddee-reference/old-repo`, which is a different
repository: 38 of 327 files over 300 lines, 5 orientation filters.) The rebuild is at the end of Phase 1 (firmware,
core, protocol), while the old repo also has apps, backend, ML and video, so raw file counts favour the rebuild. The
duplication rows are the fair comparison. Each number comes from the command beside it.

| Measure | Old | New | How counted |
|---|---|---|---|
| Implementations of the stroke-type rules | 4 (`ShotAnalyzer.swift`, firmware `shot.cpp`, `ml/stroke_system/rules.py`, `tools/shot_type_check.py`) | 1 (`core/src/shot.c`; Python, Swift, firmware and replay call it) | grep for the analyzer's thresholds (volley 45°, serve vertical, 600 rpm), then reading each hit |
| Orientation filter implementations | 6 (`Orientation.swift`, `impact.cpp`, `shot.cpp`, `ml/stroke_system/orientation.py`, `robot/eval_orientation_filter.py`, `tools/shot_type_check.py`) | 1 (`core/src/orient.c`) | the script's Mahony/Madgwick grep (9 files), then reading each hit: 6 define a filter, 3 only use or mention one |
| Firmware `main` | 774 lines (`firmware/src/main.cpp`) | 88 lines (`firmware/main/main.c`) | `wc -l` |
| Source files over 300 lines | 41 of 331 | 6 of 140 | `python3 tools/kiro/compare_old_repo.py <clone of the old repo>` |
| Test files | 56 | 72 | same script |
| Hypothesis property tests | 0 | 19 | same script (`@given` + state machines) |
| Requirements with IDs (EARS) | 0 (no file says SHALL) | 96 across 5 specs | `grep -c '^\*\*[A-Z]+-[0-9]+' .kiro/specs/*/requirements.md` |
| Wire protocol definitions | hand-written per language (`firmware/include/protocol.h`, `Protocol.swift`) | 1 schema, generated C/Swift/Python/TS | `protocol/racket.proto.yaml`; drift check in CI |

What the duplication cost the old project: the gyro scale bug (firmware 1.5/1.6 read the gyro 2× high) shows up as
separate fixes in several places: a halving note in `ShotAnalyzer.swift`, a gyro-scale argument in
`tools/shot_type_check.py`, and a re-recorded `runs_gyrofix` data set for the robot runs. In the rebuild the scale lives in
one function and one `config.h` entry, and the fixture curator checks every legacy fixture carries exactly one ×0.5
correction.
