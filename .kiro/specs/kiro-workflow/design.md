# Kiro workflow: design

## Layout
```
.kiro/
  agents/        firmware-reviewer.md  fixture-curator.md  eval-runner.md
  hooks/         *.json (v1): stop-test-commit, firmware-host-tests, golden-guard, golden-intent,
                 core-protocol-tests, new-file-deps, protocol-schema-drift (last three converted from IDE 0.x)
  settings/      mcp.json (racket, github)
  steering/      principles product structure tech (always) | core firmware protocol (fileMatch)
                 | hardware-facts bench-run (manual)
  specs/kiro-workflow/
tools/kiro/      hook scripts (Python, stdlib only) + kiro_check.py (format and reference checker)
tools/racket_mcp/  uv project: racket-mcp server
firmware/host/pbt/ test-only cffi build of firmware host modules + Hypothesis tests
core/bindings/python/tests/test_properties.py
docs/kiro/       USAGE.md hook-log.md pbt-findings.md powers.md evidence/
```
`tools/` imports no package (structure.md), so racket-mcp calls the bench scripts as subprocesses
(`uv run --group bench python firmware/bench/...`) and reads the USB console with pyserial; it never imports
`protocol/generated`.

## Hooks
All hook logic lives in `tools/kiro/*.py`, so it is unit-tested; the JSON only names the script.

| File | Trigger | Matcher | Action |
|---|---|---|---|
| `stop-test-commit.json` | `Stop` | | command `python3 tools/kiro/stop_hook.py`, timeout 900 |
| `firmware-host-tests.json` | `PostFileSave` | `(^\|/)firmware/` | command `make firmware-test`, timeout 600 |
| `golden-intent.json` | `PromptSubmit` | | command `python3 tools/kiro/golden_guard.py intent` |
| `golden-guard.json` | `PreToolUse` | `write`, `shell` | command `python3 tools/kiro/golden_guard.py check` |
| converted three | `PostFileSave` / `FileCreate` | path regex | command where the old prompt only ran make; agent where judgement is needed |

**Stop hook.** `git status --porcelain` -> changed paths -> module map (`core/` -> `make core-test`, `protocol/` ->
`make protocol-check`, `firmware/` -> `make firmware-test`, `replay/`/`fixtures/` -> `make golden shots`,
`tools/` -> `make tools-test`, `tools/racket_mcp/` -> its pytest, `firmware/host/pbt/` and
`core/bindings/python/` -> `make pbt`). Tests fail -> exit 1, stderr to the agent, no commit. Pass -> if the index has
staged files, `git commit` with a message from `.kiro/state/commit-message` (else `kiro: <files>`), then
`git push origin <branch>`; refuses `main`/`master` and detached HEAD. The agent stages a task's files by name; the
hook never runs `git add`, so unrelated work in the tree (Phase 1) is never swept in.

**Golden guard.** `intent` mode reads `USER_PROMPT`; if it contains "update goldens" (any case) it writes
`.kiro/state/allow-goldens`, else deletes it. `check` mode reads the PreToolUse JSON on stdin; if any path in
`tool_input`, or the shell command text, names `*.golden.txt` or `golden-update`/`shots-update`, and the marker is
absent, it exits 2 with the reason on stderr (the tool call is blocked). `.kiro/state/` is gitignored.

**Bench run.** `.kiro/steering/bench-run.md`, `inclusion: manual`, so `/bench-run` in chat loads it: find the port,
flash, check `status`/`reset-reason`, then each DEMO.md section, using racket-mcp tools when connected.

## racket-mcp
Python 3.12, `mcp` SDK (FastMCP), pinned. Tools:

| Tool | How | Needs |
|---|---|---|
| `racket_status` | USB console `status` | serial |
| `read_crash_log` | USB console `reset-reason` | serial |
| `capture_hits(seconds)` | `cli.py --seconds N --json tmp` | Bluetooth |
| `run_exactly_once(swing_seconds)` | `exactly_once.py` | Bluetooth + a person swinging |

Transports: stdio (Kiro launches it; works for serial tools) and streamable HTTP on `127.0.0.1:8765`, started by
the user in Terminal so macOS grants Bluetooth to that Terminal. mcp.json registers the HTTP URL. Each tool returns
`{ok, exit_code, output}`; a missing port or a BLE scan failure is reported by name. The command runner is injected,
so tests use a fake.

## Steering split
`core.md` (fileMatch `core/**`), `firmware.md` (`firmware/**`), `protocol.md` (`protocol/**`) take the
package-specific parts of `structure.md`/`tech.md`/`principles.md`; the always files keep only what applies to every
package. Facts become references: pins and mic setup -> `#[[file:core/include/rk/config.h]]` lines or ADRs, versions
-> `#[[file:platformio.ini]]`-style references, decisions -> `docs/adr/`. `tools/kiro/kiro_check.py` parses front
matter, checks inclusion values, and resolves every `#[[file:...]]` (and line ranges) - run in `make ci`.

## Property-based tests
Core: through `tb_core` (existing cffi binding). Firmware: `firmware/host/pbt/_build.py` compiles `ringbuf.c`,
`storage.c`, `storage_fake.c`, `backlog.c`, `link_sm.c`, `sampling.c` with core and `tb_proto.c` into a test-only
extension (cdef from the real headers, as the core binding does). No firmware source changes.

Stateful exactly-once model (`hypothesis.stateful.RuleBasedStateMachine`): rules `hit`, `connect`, `disconnect`,
`deliver_some`, `ack`, `reboot` (rebuild backlog from the same fake flash, as on power loss), `tick`. Model: set of
shot ids created, set acked. Invariants: every created id is acked or still pending (none lost); no id is acked twice;
every copy sent of an id is byte-identical.

## Correctness properties
Property marks for the other specs live in their own `design.md` (KW-17). This spec's own properties:

### Property 1: golden guard blocks every golden write without intent
*For any* tool input naming a path ending in `.golden.txt`, with no intent marker, `check` exits 2.
**Validates: Requirements KW-10**
Test: `tools/kiro/tests/test_hooks.py::test_property_1_every_golden_write_without_intent_is_blocked`

### Property 2: stop hook pushes exactly when the branch is not protected
*For any* branch name, the hook pushes staged work exactly when the branch is not main or master.
**Validates: Requirements KW-7**
Test: `tools/kiro/tests/test_stop_hook.py::test_property_2_pushes_iff_branch_is_not_protected`

### Property 3: steering references resolve
*For every* `#[[file:...]]` in `.kiro/steering/`, the file (and line range) exists.
**Validates: Requirements KW-16**
Test: `tools/kiro/tests/test_kiro_check.py::test_property_3_line_ranges_resolve_iff_inside`

## Testing strategy
`tools/kiro/tests/` (pytest, in `make tools-test`): hook scripts with fake git and fake stdin, including the three
properties above via Hypothesis. `tools/racket_mcp/tests/`: tools with a fake runner, plus an in-process MCP client
that lists tools. `make pbt`: the Hypothesis suites (fixed `derandomize` profile in CI, a longer `explore` profile by
hand). Agents: `kiro-cli agent validate` per file, plus one recorded run each.

## Risks
- Kiro CLI is not logged in here: agent runs need `kiro-cli login` by the user.
- Bluetooth needs the user's Terminal; serial tools work from the sandbox.
- GitHub MCP needs a token the user creates; the config only names the variable.
- Powers that need accounts (Supabase) wait for the user.
