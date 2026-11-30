# Coach (Phase 3): design

Approved 2026-11-18. Model and runtime facts: ADR 0011.

## Parts
| Part | Where | Job |
|---|---|---|
| Tool schemas | `agent/tools.yaml` -> `agent/generated/{swift,python}` (`make agent-tools`) | the one list of tools, arguments (closed word lists) and facts |
| `PromptFormat`, `ToolCallParser` | `apple/AgentKit` | LFM2.5 chat format; reads native and JSON calls, keeps only calls that match the schema |
| `NumberGuard` | `apple/AgentKit` | fills `{fact}` placeholders; refuses digits, number words and unknown placeholders in model text |
| `CoachEngine` | `apple/AgentKit` | ask -> model picks a tool -> code runs it -> model words the answer -> guard -> one retry -> code-written answer |
| `DrillLibrary` | `apple/AgentKit` | fixed drills; reps, sets and rest set in code |
| `LlamaRuntime` | `apple/AgentKit` target `AgentKitLlama` | llama.cpp on the device; fresh KV cache per request, fixed seed |
| `ServerRuntime` | `apple/AgentKit` | local OpenAI-compatible server, same prompt format via `/v1/completions` |
| `CoachTools` | `apple/App/Sources/Coach` | answers the tools from stored shots (StrokeLab, sessions); formats every number |
| `CoachStore`, `CoachView`, `CoachSettingsView` | `apple/App/Sources/Coach` | download + check, chat, cards, settings |

## Flow of one question
```
player question
  -> model pass 1 (tools listed)   -> tool call, or none (keyword router, marked in the trace)
  -> CoachTools.run(call)          -> numbers (formatted by code), words, card, fallback sentence
  -> model pass 2 (facts as "- label: {name}") -> text with placeholders
  -> NumberGuard.fill              -> ok | digits -> retry once -> app-written fallback
```
The model sees numbers only as `{name}`. Words it may repeat never hold digits (tested).

## Builds
`TennisBuddee` links `AgentKitLlama`; `TennisBuddeeDev` does not (llama.cpp has no iOS simulator slice) and is
what `make app-test` and `make app-uitest` run.

## Proof
| Test | Proves |
|---|---|
| `AgentKitTests` (20) | parser, guard, prompt format, drills, engine flow with a scripted model |
| `CoachAppTests` (5) | tools give numbers only as placeholders, drill counting, router |
| `TapEverythingTests.testCoachButtons` | every coach button opens the coach (CO-6) |
| `make agent-eval MODEL=...` | real model: call accuracy >= 0.80 and fallback rate <= 0.20 (CO-9) |
