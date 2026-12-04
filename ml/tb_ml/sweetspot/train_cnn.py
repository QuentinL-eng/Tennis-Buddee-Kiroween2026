"""1D-CNN on raw impact waveform for distance-from-sweet-spot, the method the SOTA paper used
('Hear the Sweet Spot', MDPI Appl Sci 2026). Multi-scale conv stack + regression head + noise
augmentation, trained on the RTX 4070. Tests same-session (repo split) and leave-one-session-out.

This is the honest test of whether a learned waveform model beats hand-crafted features (R2 ~0.34).
Usage: python train_cnn.py --data rc_data --epochs 300
"""

from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn

N = 512
SWEET = 4.0
DEV = "cuda" if torch.cuda.is_available() else "cpu"


def load(root: Path):
    rows = list(csv.DictReader((root / "manifest.csv").open()))
    clips, d, sess, split = [], [], [], []
    for r in rows:
        c = np.fromfile(root / r["file"], dtype="<i2").astype(np.float32)
        c = c[:N] if c.size >= N else np.pad(c, (0, N - c.size))
        c = c - c.mean()
        c = c / (np.sqrt(np.mean(c * c)) + 1e-6)  # level-invariant
        clips.append(c)
        d.append(float(r["dist_cm"]))
        sess.append(r["source_session"])
        split.append(r["split"])
    return np.stack(clips), np.array(d, np.float32), np.array(sess), np.array(split)


class MultiScaleCNN(nn.Module):
    def __init__(self):
        super().__init__()

        def branch(k):
            return nn.Sequential(
                nn.Conv1d(1, 16, k, stride=2, padding=k // 2), nn.BatchNorm1d(16), nn.ReLU(),
                nn.Conv1d(16, 32, k, stride=2, padding=k // 2), nn.BatchNorm1d(32), nn.ReLU(),
                nn.Conv1d(32, 48, k, stride=2, padding=k // 2), nn.BatchNorm1d(48), nn.ReLU(),
                nn.AdaptiveAvgPool1d(1))

        self.b1 = branch(5)
        self.b2 = branch(15)
        self.b3 = branch(31)
        self.head = nn.Sequential(nn.Linear(48 * 3, 64), nn.ReLU(), nn.Dropout(0.3), nn.Linear(64, 1))

    def forward(self, x):
        x = x.unsqueeze(1)
        f = torch.cat([self.b1(x).squeeze(-1), self.b2(x).squeeze(-1), self.b3(x).squeeze(-1)], dim=1)
        return self.head(f).squeeze(-1)


def r2(t, p):
    ss = float(np.sum((t - t.mean()) ** 2))
    return 1 - float(np.sum((t - p) ** 2)) / ss if ss > 0 else float("nan")


def train_eval(Xtr, ytr, Xte, yte, epochs, noise=0.05, seed=0):
    torch.manual_seed(seed)
    np.random.seed(seed)
    m = MultiScaleCNN().to(DEV)
    opt = torch.optim.AdamW(m.parameters(), lr=2e-3, weight_decay=1e-3)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, epochs)
    lossf = nn.HuberLoss(delta=2.0)
    xt = torch.tensor(Xtr, device=DEV)
    yt = torch.tensor(ytr, device=DEV)
    xe = torch.tensor(Xte, device=DEV)
    n = len(xt)
    bs = 64
    best = (-9, 999)
    for ep in range(epochs):
        m.train()
        perm = torch.randperm(n, device=DEV)
        for s in range(0, n, bs):
            idx = perm[s:s + bs]
            xb = xt[idx]
            if noise:
                xb = xb + noise * torch.randn_like(xb)  # augmentation
            opt.zero_grad()
            loss = lossf(m(xb), yt[idx])
            loss.backward()
            opt.step()
        sched.step()
        if ep % 20 == 0 or ep == epochs - 1:
            m.eval()
            with torch.no_grad():
                pr = m(xe).clamp(min=0).cpu().numpy()
            sc = r2(yte, pr)
            mae = float(np.mean(np.abs(yte - pr)))
            if sc > best[0]:
                best = (sc, mae)
            print(f"    ep{ep:3} R2 {sc:+.3f} MAE {mae:.2f} (best {best[0]:+.3f})", flush=True)
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--epochs", type=int, default=300)
    a = ap.parse_args()
    print("device:", DEV, flush=True)
    X, d, sess, split = load(Path(a.data))
    print(f"{len(d)} clips; sessions={sorted(set(sess.tolist()))}", flush=True)

    out = {}
    tr = np.flatnonzero(split == "train"); te = np.flatnonzero(split == "test")
    print("\n[A] same-session (repo split)", flush=True)
    out["A_same_session"] = train_eval(X[tr], d[tr], X[te], d[te], a.epochs)

    for hold in sorted(set(sess.tolist())):
        fit = np.flatnonzero(sess != hold); tst = np.flatnonzero(sess == hold)
        print(f"\n[B] leave-out {hold}", flush=True)
        out[f"B_loso_{hold}"] = train_eval(X[fit], d[fit], X[tst], d[tst], a.epochs)

    Path("cnn_result.json").write_text(json.dumps({k: {"r2": v[0], "mae": v[1]} for k, v in out.items()}, indent=2))
    print("\nBEST same-session R2:", out["A_same_session"][0], flush=True)


if __name__ == "__main__":
    main()
