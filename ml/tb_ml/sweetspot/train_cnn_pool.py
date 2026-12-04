"""GPU 1D-CNN, 5-fold CV over the full 473-clip pool (all 3 sessions mixed). This is the honest
'train on representative hits, predict held-out hits' number. Out-of-fold predictions give one
R2 over all 473 clips. Usage: python train_cnn_pool.py --epochs 250"""

from __future__ import annotations

import argparse

import numpy as np
import torch
import torch.nn as nn

N = 512
DEV = "cuda" if torch.cuda.is_available() else "cpu"


class MultiScaleCNN(nn.Module):
    def __init__(self):
        super().__init__()

        def branch(k):
            return nn.Sequential(
                nn.Conv1d(1, 16, k, 2, k // 2), nn.BatchNorm1d(16), nn.ReLU(),
                nn.Conv1d(16, 32, k, 2, k // 2), nn.BatchNorm1d(32), nn.ReLU(),
                nn.Conv1d(32, 48, k, 2, k // 2), nn.BatchNorm1d(48), nn.ReLU(),
                nn.AdaptiveAvgPool1d(1))

        self.b = nn.ModuleList([branch(5), branch(15), branch(31)])
        self.head = nn.Sequential(nn.Linear(48 * 3, 64), nn.ReLU(), nn.Dropout(0.3), nn.Linear(64, 1))

    def forward(self, x):
        x = x.unsqueeze(1)
        f = torch.cat([b(x).squeeze(-1) for b in self.b], dim=1)
        return self.head(f).squeeze(-1)


def norm(clips):
    X = clips.astype(np.float32)
    X = X - X.mean(1, keepdims=True)
    X = X / (np.sqrt((X * X).mean(1, keepdims=True)) + 1e-6)
    return X


def r2(t, p):
    ss = float(np.sum((t - t.mean()) ** 2))
    return 1 - float(np.sum((t - p) ** 2)) / ss if ss > 0 else float("nan")


def fit_fold(Xtr, ytr, Xte, epochs, noise=0.05, seed=0):
    torch.manual_seed(seed)
    m = MultiScaleCNN().to(DEV)
    opt = torch.optim.AdamW(m.parameters(), lr=2e-3, weight_decay=1e-3)
    sch = torch.optim.lr_scheduler.CosineAnnealingLR(opt, epochs)
    lf = nn.HuberLoss(delta=2.0)
    xt = torch.tensor(Xtr, device=DEV); yt = torch.tensor(ytr, device=DEV)
    xe = torch.tensor(Xte, device=DEV)
    n = len(xt); bs = 64
    for ep in range(epochs):
        m.train()
        for idx in torch.randperm(n, device=DEV).split(bs):
            xb = xt[idx] + noise * torch.randn(len(idx), N, device=DEV)
            opt.zero_grad(); lf(m(xb), yt[idx]).backward(); opt.step()
        sch.step()
    m.eval()
    with torch.no_grad():
        return m(xe).clamp(min=0).cpu().numpy()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=250)
    ap.add_argument("--folds", type=int, default=5)
    a = ap.parse_args()
    print("device", DEV, flush=True)
    z = np.load("pool.npz", allow_pickle=True)
    X = norm(z["clips"]); d = z["dist"].astype(np.float32); sess = z["sess"]
    n = len(d)
    print(f"{n} clips, dist std {d.std():.2f}", flush=True)

    rng = np.random.default_rng(7)
    order = rng.permutation(n)
    folds = np.array_split(order, a.folds)
    oof = np.full(n, np.nan, np.float32)
    for i, te in enumerate(folds):
        tr = np.setdiff1d(order, te)
        oof[te] = fit_fold(X[tr], d[tr], X[te], a.epochs, seed=i)
        print(f"  fold {i}: n_test {len(te)}  fold R2 {r2(d[te], oof[te]):+.3f}", flush=True)

    overall = r2(d, oof)
    mae = float(np.mean(np.abs(d - oof)))
    print(f"\nPOOLED 5-fold out-of-fold R2 = {overall:+.3f}  MAE {mae:.2f} cm", flush=True)
    # per-session breakdown of the pooled predictions
    for s in sorted(set(sess.tolist())):
        msk = sess == s
        print(f"  {s}: R2 {r2(d[msk], oof[msk]):+.3f}", flush=True)


if __name__ == "__main__":
    main()
