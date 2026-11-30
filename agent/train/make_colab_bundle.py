"""Package the scripts and train/dev splits for Google Colab (Principle 10: never packs test.jsonl).

    uv run --frozen python agent/train/make_colab_bundle.py
"""

from __future__ import annotations

import hashlib
import json
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPLITS = ROOT / "agent/dataset/splits.json"
DATASET = ROOT / "runs/dataset"
TRAIN_DIR = ROOT / "agent/train"
OUT = ROOT / "runs/colab_bundle.zip"


def sha256_jsonl(path: Path) -> str:
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]
    return hashlib.sha256("\n".join(json.dumps(r, sort_keys=True) for r in rows).encode()).hexdigest()


def main() -> int:
    splits = json.loads(SPLITS.read_text(encoding="utf-8"))["splits"]
    for name in ("train", "dev"):
        p = DATASET / f"{name}.jsonl"
        if not p.exists():
            print(f"missing {p}: run PYTHONPATH=agent:agent/generated/python uv run --frozen python -m dataset.build", file=sys.stderr)
            return 1
        got = sha256_jsonl(p)
        want = splits[name]["sha256"]
        if got != want:
            print(f"{name}.jsonl sha256 mismatch ({got[:12]} != {want[:12]}): rebuild dataset first", file=sys.stderr)
            return 1

    OUT.parent.mkdir(parents=True, exist_ok=True)
    files = [
        (TRAIN_DIR / "train_lora.py", "scripts/train_lora.py"),
        (TRAIN_DIR / "merge.py", "scripts/merge.py"),
        (SPLITS, "splits.json"),
        (DATASET / "train.jsonl", "data/train.jsonl"),
        (DATASET / "dev.jsonl", "data/dev.jsonl"),
    ]
    with zipfile.ZipFile(OUT, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for src, arc in files:
            zf.write(src, arc)
    size_kb = OUT.stat().st_size / 1024
    print(f"wrote {OUT.relative_to(ROOT)} ({size_kb:.1f} KiB, train={splits['train']['examples']}, dev={splits['dev']['examples']}, no test split)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
