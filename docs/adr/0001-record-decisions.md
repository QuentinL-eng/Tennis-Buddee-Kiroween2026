# 0001. Record decisions as ADRs

Status: accepted (2026-11-11)

## Context
The old build kept planning docs in the tree as a "historical archive". They drifted from the code and nobody
knew which ones still described the system.

## Decision
Every decision that changes tools, versions or architecture is a short record in `docs/adr/NNNN-title.md`
with Context, Decision and Consequences, at most one page. A superseded ADR is marked "superseded by NNNN",
not edited to say something new. No other design prose lives in the main tree; specs live in `.kiro/specs/`.

## Consequences
History of decisions is kept in one place. Experiment output goes in gitignored `runs/` and is summarised in
an ADR only when a decision depends on it.
