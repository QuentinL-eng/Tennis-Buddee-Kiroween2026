"""Push distance-from-sweet-spot R2 as high as honestly possible, audio only.

Strategy: train on a large synthetic set (randomized racket/mic, repo synth.py) blended with real
clips, then evaluate on HELD-OUT REAL data. Two honest test protocols:
  A. repo TEST split (same sessions as train)   -- easier, same-day ceiling
  B. leave-one-session-out                        -- the number that must clear 0.8 to be real

Features: rich spectral + envelope (repo compare_models.py) PLUS extra decay/band-ratio features.
Models: gradient boosting and RBF kernel ridge; HistGradientBoosting if sklearn has it.

Usage: python train_distance.py --data rc_data --synth 8000
"""

from __future__ import annotations

import argparse
import csv
import math
from pathlib import Path

import numpy as np
from scipy.fft import dct

import synth  # repo synthetic clip generator (make_dataset, N, PRE)

N = 512
SWEET = 4.0


def feats(clip):
    raw = np.asarray(clip, dtype=np.float64)[:N]
    if raw.size < N:
        raw = np.pad(raw, (0, N - raw.size))
    centered = raw - raw.mean()
    rms = np.sqrt(np.mean(centered ** 2))
    x = centered / max(rms, 1)

    def spectrum(seg, bands):
        nfft = 1 << (len(seg) - 1).bit_length()
        p = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), n=nfft)) ** 2
        p = p[1:]
        p /= max(float(p.sum()), 1e-20)
        return np.log10(np.array([q.sum() for q in np.array_split(p, bands)]) + 1e-8), p

    full, power = spectrum(x, 64)
    early, _ = spectrum(x[:len(x) // 2], 32)
    later, _ = spectrum(x[len(x) // 2:], 32)
    cep = dct(full, type=2, norm="ortho")[1:17]
    freq = np.fft.rfftfreq(2 * len(power), 1 / 16000)[1:]
    centroid = float(np.sum(freq * power)) / 8000
    bw = float(np.sqrt(np.sum((freq / 8000 - centroid) ** 2 * power)))
    cum = np.cumsum(power)
    roll = [float(freq[min(np.searchsorted(cum, q), len(freq) - 1)] / 8000) for q in (.25, .5, .75, .85, .95)]
    # band energy ratios (low frame ring vs high string pop)
    lo = float(power[: len(power) // 8].sum())
    hi = float(power[len(power) // 4:].sum())
    ratio = math.log10((lo + 1e-9) / (hi + 1e-9))
    # envelope + decay
    env = np.sqrt(np.mean(x.reshape(32, -1) ** 2, axis=1))
    env_n = env / max(float(env.sum()), 1e-12)
    pk = int(np.argmax(env))
    tail = env[pk:]
    decay = float(np.polyfit(np.arange(tail.size), np.log(tail + 1e-4), 1)[0]) if tail.size > 3 else 0.0
    stats = [centroid, bw, *roll, ratio, decay, float(np.sum(power ** 2)),
             float(np.mean(np.abs(np.diff(x)))), float(np.mean(x ** 4)), float(np.log10(rms + 1))]
    return np.concatenate([full, early, later, cep, np.log10(env_n + 1e-8), stats,
                           [np.mean(x[:-1] * x[1:]), np.mean(x[:-16] * x[16:])]]).astype(np.float32)


def load_real(root: Path):
    rows = list(csv.DictReader((root / "manifest.csv").open()))
    X, d, sess, split = [], [], [], []
    for r in rows:
        c = np.fromfile(root / r["file"], dtype="<i2")
        X.append(feats(c))
        d.append(float(r["dist_cm"]))
        sess.append(r["source_session"])
        split.append(r["split"])
    return np.vstack(X), np.array(d), np.array(sess), np.array(split)


def make_synth(n, seed, spread=1.0):
    clips, dist = synth.make_dataset(n, seed=seed, spread=spread)
    X = np.vstack([feats(c) for c in clips])
    return X, dist.astype(np.float64)


def r2(t, p):
    ss = float(np.sum((t - t.mean()) ** 2))
    return 1 - float(np.sum((t - p) ** 2)) / ss if ss > 0 else float("nan")


def mae(t, p):
    return float(np.mean(np.abs(t - p)))


def build_models():
    from sklearn.ensemble import GradientBoostingRegressor, RandomForestRegressor
    from sklearn.kernel_ridge import KernelRidge
    from sklearn.pipeline import make_pipeline
    from sklearn.preprocessing import StandardScaler
    m = {
        "gbr": make_pipeline(StandardScaler(), GradientBoostingRegressor(
            n_estimators=600, max_depth=3, learning_rate=0.03, subsample=0.8, random_state=0)),
        "rf": RandomForestRegressor(n_estimators=500, max_depth=None, min_samples_leaf=3, random_state=0, n_jobs=-1),
        "krr_rbf": make_pipeline(StandardScaler(), KernelRidge(alpha=0.5, kernel="rbf", gamma=0.02)),
    }
    try:
        from sklearn.ensemble import HistGradientBoostingRegressor
        m["hgb"] = make_pipeline(StandardScaler(), HistGradientBoostingRegressor(
            max_iter=800, max_depth=None, learning_rate=0.05, l2_regularization=1.0, random_state=0))
    except Exception:
        pass
    return m


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--synth", type=int, default=8000)
    ap.add_argument("--spread", type=float, default=1.0)
    a = ap.parse_args()

    Xr, dr, sess, split = load_real(Path(a.data))
    print(f"real: {len(dr)} clips, {Xr.shape[1]} features, sessions={sorted(set(sess))}")
    Xs, ds = (make_synth(a.synth, seed=1, spread=a.spread) if a.synth else (np.empty((0, Xr.shape[1])), np.array([])))
    print(f"synth: {len(ds)} clips (spread {a.spread})")

    models = build_models()

    def eval_split(name, tr_idx, te_idx, add_synth):
        Xtr = Xr[tr_idx]
        ytr = dr[tr_idx]
        if add_synth and len(ds):
            Xtr = np.vstack([Xtr, Xs])
            ytr = np.concatenate([ytr, ds])
        print(f"\n--- {name}  (train {len(ytr)}{' +synth' if add_synth else ''}, test {len(te_idx)}) ---")
        best = -9
        for nm, m in models.items():
            m.fit(Xtr, ytr)
            pr = np.clip(m.predict(Xr[te_idx]), 0, None)
            sc = r2(dr[te_idx], pr)
            print(f"  {nm:8} R2 {sc:+.3f}  MAE {mae(dr[te_idx], pr):.2f} cm")
            best = max(best, sc)
        return best

    tr = np.flatnonzero(split == "train")
    te = np.flatnonzero(split == "test")
    eval_split("A: repo split, real only", tr, te, False)
    eval_split("A: repo split, real+synth", tr, te, True)

    for hold in sorted(set(sess)):
        fit = np.flatnonzero(sess != hold)
        tst = np.flatnonzero(sess == hold)
        eval_split(f"B: leave-out {hold}, real only", fit, tst, False)
        eval_split(f"B: leave-out {hold}, real+synth", fit, tst, True)


if __name__ == "__main__":
    main()
