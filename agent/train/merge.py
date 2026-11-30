"""Fold a LoRA adapter into the base weights and save a plain Hugging Face model (requirement CQ-13).

    python merge.py --model C:\\tb-train\\models\\LFM2.5-1.2B-Instruct --adapter C:\\tb-train\\out\\run1\\adapter --out C:\\tb-train\\out\\run1\\merged

Then convert it with llama.cpp (convert_hf_to_gguf.py --outtype f16) and quantize to Q4_0 with llama-quantize.
"""

from __future__ import annotations

import argparse

import torch
from peft import PeftModel
from transformers import AutoModelForCausalLM, AutoTokenizer


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True)
    ap.add_argument("--adapter", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    base = AutoModelForCausalLM.from_pretrained(a.model, dtype=torch.bfloat16)
    merged = PeftModel.from_pretrained(base, a.adapter).merge_and_unload()
    merged.save_pretrained(a.out, safe_serialization=True)
    AutoTokenizer.from_pretrained(a.model).save_pretrained(a.out)
    print(f"merged model in {a.out}")


if __name__ == "__main__":
    main()
