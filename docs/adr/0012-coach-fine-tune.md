# 0012 Coach fine-tune: LoRA on the laptop, tips from a vetted library

Status: accepted 2026-11-18 (Quentin approved the coach-v2 spec). Results below are filled in as runs finish.

## Decision
- Advice comes only from the tip library in `agent/tips/` (CQ-4). Code finds the pattern (`diagnose`); the model words the chosen tip.
- A player level (new, club, pro) changes the words, never the facts. Word lists live in `agent/levels.yaml`; `TermGuard` refuses model text with a word above the level.
- The model is fine-tuned with LoRA on Google Colab (L4/A100 via `agent/train/colab_train.ipynb`, using Colab credits approved by Quentin on 2026-11-22) or on the RTX 4070 laptop (`agent/train/run1.bat`). Modal credits stay unspent unless Quentin approves.

## Facts (checked 2026-11-18)
| Fact | Value |
|---|---|
| Base | LiquidAI/LFM2.5-1.2B-Instruct, bf16 safetensors (ADR 0011 has the licence) |
| Laptop | RTX 4070 Laptop GPU, 8 GB, driver supports CUDA 13; Windows, Python 3.12 venv in `C:\tb-train\venv` |
| Packages | torch 2.14.1+cu126, transformers 5.23.0, peft 0.21.3, bitsandbytes 0.50.2, trl 1.18.1, accelerate 1.16.0, datasets 5.2.0 |
| Method | LoRA rank 16, alpha 32, dropout 0.05, all linear layers, bf16 base (no 4-bit needed), learning rate 2e-4 cosine, 2 epochs, effective batch 16 |
| Loss | on the completion only (tool call or answer); the prompt is the exact text `CoachEngine` sends |
| Memory and speed | peak 3.3 GiB; 17 s per step of 16 examples; 470 steps is about 2.3 h |
| Data | `python -m dataset.build`: 3,756 train, 480 dev, 576 test examples; hashes in `agent/dataset/splits.json` |
| Splits | players by hash of id, question wordings by hash of the template; the one real player is test only |
| Export | merge (`agent/train/merge.py`), `convert_hf_to_gguf.py` f16, then `llama-quantize` Q4_0 from llama.cpp b12500 on the Mac |

## Pass bars (CQ-15), on the exported GGUF, dev split while tuning, test split once
Right tool 0.90, app-written answers 0.10 at most, right tip 0.85, no word above the level reaches the player, no digit outside a placeholder.

## Baseline before training (dev, 240 questions, base GGUF, Mac)
Right tool 0.61, app-written 0.14, right tip 0.43. The base model often answers in prose instead of calling a tool.

## Risks
- The base GGUF is quantisation-aware (QAD Q4_0). A merged model quantised afterwards can lose accuracy, so the eval runs on the exported file. If Q4_0 falls short, Q8_0 is the fallback (larger download).
- Tip thresholds are `assumed`. Tips ship only when a person has signed them (CQ-6).
- One real player, partial data. The synthetic players are labelled and bracket the real ranges.
- Off-topic refusal chats are not in the data: the engine has no tool-free path yet.

## Results
(to be filled in: trained dev table, test table once, iPhone 16 speed and memory)
