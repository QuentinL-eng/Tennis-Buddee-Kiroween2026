"""LoRA fine-tune of LFM2.5-1.2B-Instruct on the coach dataset (requirement CQ-11). Runs on the RTX 4070 laptop.

    python train_lora.py --model C:\\tb-train\\models\\LFM2.5-1.2B-Instruct --data C:\\tb-train\\data --out C:\\tb-train\\out\\run1

Every example is a prompt (the exact text CoachEngine sends) and a completion (the tool call or the answer). Loss is on the
completion only. Nothing here reads the test split: it is evaluated once per release, by the app's harness, on the exported file.
Output is a LoRA adapter; merge.py folds it into the weights.
"""

from __future__ import annotations

import argparse
import json
import math
import random
import time
from pathlib import Path

import torch
from peft import LoraConfig, get_peft_model
from transformers import AutoModelForCausalLM, AutoTokenizer, BitsAndBytesConfig, get_cosine_schedule_with_warmup


def read(path: Path) -> list[dict]:
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def encode(tok, row: dict, max_len: int):
    """Token ids and labels; the prompt is masked (-100) so only the completion is learned. None when too long."""
    prompt = tok(row["prompt"], add_special_tokens=False).input_ids  # the prompt already starts with <|startoftext|>
    completion = tok(row["completion"], add_special_tokens=False).input_ids
    if len(prompt) + len(completion) > max_len:
        return None
    ids = prompt + completion
    return torch.tensor([ids]), torch.tensor([[-100] * len(prompt) + completion])


@torch.no_grad()
def dev_loss(model, batch, amp_dtype: torch.dtype) -> float:
    model.eval()
    total, count = 0.0, 0
    for ids, labels in batch:
        with torch.autocast("cuda", dtype=amp_dtype):
            out = model(input_ids=ids.cuda(), labels=labels.cuda())
        n = int((labels != -100).sum())
        total += float(out.loss) * n
        count += n
    model.train()
    return total / max(count, 1)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True)
    ap.add_argument("--data", required=True, help="folder with train.jsonl and dev.jsonl")
    ap.add_argument("--out", required=True)
    ap.add_argument("--bits", type=int, default=16, choices=[4, 16], help="4 = QLoRA (bitsandbytes), 16 = bf16/fp16 base")
    ap.add_argument("--dtype", default="auto", choices=["auto", "bf16", "fp16"], help="auto picks bf16 on Ampere+ else fp16")
    ap.add_argument("--rank", type=int, default=16)
    ap.add_argument("--alpha", type=int, default=32)
    ap.add_argument("--lr", type=float, default=2e-4)
    ap.add_argument("--epochs", type=float, default=2.0)
    ap.add_argument("--accum", type=int, default=16)
    ap.add_argument("--max-len", type=int, default=2048)
    ap.add_argument("--max-steps", type=int, default=0, help="stop early (smoke tests)")
    ap.add_argument("--eval-every", type=int, default=50)
    ap.add_argument("--dev-size", type=int, default=120)
    ap.add_argument("--seed", type=int, default=20261118)
    a = ap.parse_args()

    if not torch.cuda.is_available():
        raise SystemExit("CUDA GPU not found. In Google Colab, go to Runtime -> Change runtime type -> choose T4, L4 or A100 GPU (not TPU or CPU).")
    native_bf16 = torch.cuda.get_device_capability(0)[0] >= 8
    use_bf16 = a.dtype == "bf16" or (a.dtype == "auto" and native_bf16)
    amp_dtype = torch.bfloat16 if use_bf16 else torch.float16
    print(f"device {torch.cuda.get_device_name(0)}, dtype {'bf16' if use_bf16 else 'fp16'}, bits {a.bits}", flush=True)

    random.seed(a.seed)
    torch.manual_seed(a.seed)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    tok = AutoTokenizer.from_pretrained(a.model)
    quant = BitsAndBytesConfig(load_in_4bit=True, bnb_4bit_quant_type="nf4", bnb_4bit_compute_dtype=amp_dtype) if a.bits == 4 else None
    model = AutoModelForCausalLM.from_pretrained(a.model, dtype=amp_dtype, quantization_config=quant, device_map={"": 0})
    model.gradient_checkpointing_enable()
    model.enable_input_require_grads()
    model = get_peft_model(model, LoraConfig(r=a.rank, lora_alpha=a.alpha, lora_dropout=0.05, target_modules="all-linear",
                                             task_type="CAUSAL_LM"))
    for p in model.parameters():
        if p.requires_grad:
            p.data = p.data.float()  # adapter weights in fp32; the forward pass runs in bf16/fp16 autocast
    model.print_trainable_parameters()

    rows = read(Path(a.data) / "train.jsonl")
    dev_rows = random.Random(1).sample(read(Path(a.data) / "dev.jsonl"), a.dev_size)
    train = [e for e in (encode(tok, r, a.max_len) for r in rows) if e is not None]
    dev = [e for e in (encode(tok, r, a.max_len) for r in dev_rows) if e is not None]
    print(f"train {len(train)} of {len(rows)} (dropped {len(rows) - len(train)} over {a.max_len} tokens), dev {len(dev)}")
    lengths = sorted(int(e[0].shape[1]) for e in train)
    print(f"tokens per example: median {lengths[len(lengths) // 2]}, max {lengths[-1]}")

    steps = max(1, int(math.ceil(len(train) * a.epochs / a.accum)))
    if a.max_steps:
        steps = min(steps, a.max_steps)
    opt = torch.optim.AdamW([p for p in model.parameters() if p.requires_grad], lr=a.lr, weight_decay=0.0)
    sched = get_cosine_schedule_with_warmup(opt, max(1, int(0.05 * steps)), steps)
    scaler = torch.amp.GradScaler("cuda", enabled=not use_bf16)
    log = []
    best = float("inf")
    base_loss = dev_loss(model, dev, amp_dtype)
    print(f"step 0 dev loss {base_loss:.4f}")
    log.append({"step": 0, "dev_loss": base_loss})
    model.train()
    t0 = time.time()
    order: list[int] = []
    running = []
    for step in range(1, steps + 1):
        for _ in range(a.accum):
            if not order:
                order = random.sample(range(len(train)), len(train))
            ids, labels = train[order.pop()]
            with torch.autocast("cuda", dtype=amp_dtype):
                loss = model(input_ids=ids.cuda(), labels=labels.cuda()).loss / a.accum
            scaler.scale(loss).backward()
            running.append(float(loss) * a.accum)
        scaler.unscale_(opt)
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        scaler.step(opt)
        scaler.update()
        sched.step()
        opt.zero_grad(set_to_none=True)
        if step % 10 == 0 or step == steps:
            mem = torch.cuda.max_memory_allocated() / 2**30
            print(f"step {step}/{steps} train loss {sum(running) / len(running):.4f} lr {sched.get_last_lr()[0]:.2e} "
                  f"peak {mem:.2f} GiB {(time.time() - t0) / step:.1f} s/step", flush=True)
            running = []
        if step % a.eval_every == 0 or step == steps:
            d = dev_loss(model, dev, amp_dtype)
            log.append({"step": step, "dev_loss": d})
            print(f"step {step} dev loss {d:.4f}", flush=True)
            if d < best:
                best = d
                model.save_pretrained(out / "adapter")
                tok.save_pretrained(out / "adapter")
    (out / "log.json").write_text(json.dumps({"args": vars(a), "log": log, "best_dev_loss": best,
                                              "seconds": time.time() - t0, "peak_gib": torch.cuda.max_memory_allocated() / 2**30}, indent=1))
    print(f"done: best dev loss {best:.4f} (start {base_loss:.4f}), adapter in {out / 'adapter'}")


if __name__ == "__main__":
    main()
