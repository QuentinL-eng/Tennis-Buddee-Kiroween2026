# 0011 Coach model: LFM2.5-1.2B-Instruct, QAD Q4_0, run by llama.cpp b12500

Status: accepted 2026-11-18 (Quentin approved the coach plan).

## Decision
The coach runs LiquidAI LFM2.5-1.2B-Instruct, file `LFM2.5-1.2B-Instruct-QAD-Q4_0.gguf`, inside the app through
llama.cpp's prebuilt xcframework. The app downloads the model once from Hugging Face and refuses it unless size and
SHA-256 match the pin. A local OpenAI-compatible server (Lemonade, `llama-server`) can be used instead. No cloud.

## Facts (checked 2026-11-18)
| Fact | Value | Source |
|---|---|---|
| Model | LiquidAI/LFM2.5-1.2B-Instruct, 1.17 B parameters, 32,768 context | model card |
| File | `LFM2.5-1.2B-Instruct-QAD-Q4_0.gguf`, 695,755,488 bytes | HF repo tree API |
| SHA-256 | `bb741ebb106d543e9de114b843a3d3d73d51c74b5801e69da2abde821a0cb3e1` | HF LFS oid; matched by a local download |
| Generation | temperature 0.1, top_k 50, repetition penalty 1.05 | model card |
| Chat format | `<\|startoftext\|>`, `<\|im_start\|>role ... <\|im_end\|>`, tools as `List of tools: [...]` in the system turn, calls as `<\|tool_call_start\|>[name(arg='v')]<\|tool_call_end\|>` | chat_template.jinja |
| Licence | LFM Open License v1.0: free use, copy and redistribution; commercial use only while the user's legal entity has annual revenue under USD 10 M; ship a copy of the licence | LICENSE |
| Runtime | llama.cpp release `b12500`, `llama-b12500-xcframework.zip`, SHA-256 `59588ca2691cfddaf36c058d701c8ab606e60cd54076f7746e1bdba2abacf029`; slices `ios-arm64` and `macos-arm64_x86_64`, no iOS simulator slice | GitHub release API |

All pins live once in `agent/tools.yaml` (model) and `Package.swift` (runtime).

## Measured (Mac, M-series, Metal, 2026-11-18)
`make agent-eval`: 20 questions, call accuracy 0.95, app-written fallback 0.10, 0.5-1.6 s per answer
(two model passes). Phone timing not measured yet.

## Consequences
- The licence is fine for Tennis Buddee now. Revisit if the company passes USD 10 M revenue.
- The iOS simulator cannot run the model. Simulator tests use the `TennisBuddeeDev` app target, which leaves the
  runtime out; the real model is tested on the Mac by `make agent-eval` and on the phone by hand.
- llama.cpp v1 marks `llama_decode`/`llama_batch_*` deprecated; the runtime uses `llama_batch_ext_*` and
  `llama_process`.
- The newer LFM3-1.7B exists; the product rule names LFM2.5, smallest passing variant wins.
