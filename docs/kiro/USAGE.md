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
_Tasks 3-5._

## Custom agents
_Task 6._

## MCP
_Task 7._

## Property-based tests
_Tasks 8-11._

## Powers
_Task 12._

## Spec-driven vs vibe-coded
_Task 13: counted against `Tennis-Buddee-reference/old-repo`, every number with the command that produced it._
