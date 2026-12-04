# Kiro workflow: requirements

Make the project use Kiro's custom agents, hooks, MCP, steering, property-based tests and powers in ways that change
results, and keep evidence of each. Phase 1 firmware code is out of scope: nothing under `firmware/components/` or
`firmware/main/` changes in this spec. File formats follow Kiro's docs as read on 2026-11-12 (IDE 1.0 / CLI V3
formats; installed CLI is 3.0.0).

## Custom agents
**KW-1 Agent files**
THE SYSTEM SHALL define three custom agents in `.kiro/agents/` (Markdown with YAML front matter): `firmware-reviewer`,
`fixture-curator` and `eval-runner`, each passing `kiro-cli agent validate`.

**KW-2 firmware-reviewer is read-only**
THE firmware-reviewer agent SHALL have only read tools and a shell allowed only for `git diff`, `git log`, `git show`
and `wc`, and SHALL review a diff against `principles.md`: copied code, maths outside `core/`, shared mutable globals,
magic numbers outside `config.h`, files over ~300 lines.

**KW-3 fixture-curator**
THE fixture-curator agent SHALL check every fixture against its manifest (scales, rate, matrix, gaps, versions) and
the gyro x0.5 scale rule, and SHALL change nothing.

**KW-4 eval-runner gate**
THE eval-runner agent SHALL report the current state of the Phase 3 coach eval and SHALL report a score only when an
eval run backs it.

**KW-5 Agent evidence**
WHEN an agent is run once from the Kiro CLI, THE SYSTEM SHALL keep its output under `docs/kiro/evidence/`.

## Hooks
**KW-6 Hook format**
THE SYSTEM SHALL store every hook as a v1 JSON file in `.kiro/hooks/` with a PascalCase trigger, and SHALL use a
command action wherever the work is deterministic. The three Phase 0 hooks in the IDE 0.x format SHALL be converted.

**KW-7 Agent Stop: test, commit, push**
WHEN the agent stops, THE SYSTEM SHALL run the tests of every module with changed files, and only if they pass, SHALL
commit the files already staged and push the current branch. It SHALL never push `main` or `master`, never stage
files itself, and SHALL do nothing when no file changed.

**KW-8 Firmware save: host tests**
WHEN a file under `firmware/` is saved, THE SYSTEM SHALL run the firmware host tests and report the result.

**KW-9 Bench run on demand**
THE SYSTEM SHALL provide an on-demand "bench run" that flashes the racket and walks `firmware/bench/DEMO.md`. (Kiro IDE
1.0 cannot create new Manual hooks; the docs name a manual steering file, run as a slash command, as the
replacement.)

**KW-10 Golden guard**
WHEN a write tool or shell command would change a `*.golden.txt` file, THE SYSTEM SHALL block it unless the current
user prompt says "update goldens".

**KW-11 Hook log**
WHEN a hook catches a real problem, THE SYSTEM SHALL add a line to `docs/kiro/hook-log.md` (date, hook, problem, fix).

## MCP
**KW-12 racket-mcp tools**
THE racket-mcp server (Python, uv, `tools/racket_mcp/`) SHALL expose `racket_status`, `read_crash_log`,
`capture_hits(seconds)` and `run_exactly_once`, each returning the racket's own output and exit code, never a value
the racket did not send.

**KW-13 Runs outside the sandbox**
THE racket-mcp server SHALL be able to run as a local HTTP server bound to 127.0.0.1 that the user starts in a
Terminal with Bluetooth permission. WHEN Bluetooth or the serial port is unavailable, a tool SHALL return an error that
says which, not a timeout.

**KW-14 Registration**
THE SYSTEM SHALL register racket-mcp and the GitHub MCP server in `.kiro/settings/mcp.json` with no secret in the
file (tokens by `${VAR}` only).

## Steering
**KW-15 Scoped steering**
THE SYSTEM SHALL keep `firmware.md`, `core.md` and `protocol.md` as fileMatch steering on their folders, and SHALL
add `hardware-facts.md` as manual steering.

**KW-16 One copy of each fact**
WHERE steering states a fact that lives in a repo file (pins, constants, versions), THE SYSTEM SHALL reference the
file with `#[[file:...]]` instead of copying the value, and every reference SHALL resolve.

## Property-based tests
**KW-17 Properties marked**
THE SYSTEM SHALL mark, in each spec's design, which requirements are properties, each property naming the
requirements it validates.

**KW-18 Property tests**
THE SYSTEM SHALL test these properties with Hypothesis through Python bindings (core) and a test-only cffi build of
the firmware host modules: exactly-once delivery through backlog and link_sm under random disconnects and reboots;
sample indices never go backwards and gap counts equal missing samples (ring buffer, sampling); the orientation stays
a unit quaternion; config values stay in their stated ranges.

**KW-19 Findings**
WHEN a property test finds a bug the unit tests missed, THE SYSTEM SHALL record it in `docs/kiro/pbt-findings.md`
(property, shrunk counterexample, cause, fix or open).

## Powers
**KW-20 Powers survey**
THE SYSTEM SHALL list the Kiro powers available, install only those that fit the project, and record which and why.
WHEN a power needs an account, payment or login, THE SYSTEM SHALL ask the user first.

## Evidence and delivery
**KW-21 Usage evidence**
THE SYSTEM SHALL keep `docs/kiro/USAGE.md` current: per feature, what was set up, why, and one concrete moment it
changed the result; plus a spec-driven vs vibe-coded comparison with the old repo as baseline, using counted numbers.

**KW-22 One task, one proof, one commit**
WHEN a task of this spec is done, its proof SHALL pass, and it SHALL be committed alone (only its files) and pushed
to the `kiro-workflow` branch on origin.
