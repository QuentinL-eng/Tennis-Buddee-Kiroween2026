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
_Task 2._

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
