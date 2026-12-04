"""Fast, instrumented distance-from-sweet-spot trainer. Audio only.

Speed: batch feature extraction (one rfft over a matrix, not a Python loop), synth features cached to
synth_feats.npz so repeated runs are instant. Visibility: prints flush immediately and the summary is
written to result.json.

Honest tests:
  A. repo TEST split (same two sessions)        -- same-day ceiling
  B. leave-one-session-out                        -- the number that must clear 0.8

Usage: python train_fast.py --data rc_data --synth 20000 --spread 1.3
"""

from __future__ import annotations

import argparse
import csv
import json
import sys
import time
from pathlib import Path

import numpy as np
from scipy.fft import dct, rfft

import synth

N = 512
SWEET = 4.0
FS = 16000


def log(*a):
    print(*a, flush=True)


def batch_feats(clips):
    """clips: (M, >=N) int16/float. Returns (M, F) float32 features. Vectorized over M."""
    X = np.asarray(clips, dtype=np.float64)[:, :N]
    X = X - X.mean(axis=1, keepdims=True)
    rms = np.sqrt(np.mean(X * X, axis=1, keepdims=True))
    Xn = X / np.maximum(rms, 1.0)

    win = np.hanning(N)
    spec = np.abs(rfft(Xn * win, axis=1)) ** 2
    spec = spec[:, 1:]
    spec /= np.maximum(spec.sum(axis=1, keepdims=True), 1e-20)
    freq = np.fft.rfftfreq(N, 1 / FS)[1:]

    def logbands(S, bands):
        splits = np.array_split(np.arange(S.shape[1]), bands)
        return np.log10(np.stack([S[:, idx].sum(axis=1) for idx in splits], axis=1) + 1e-8)

    full = logbands(spec, 64)

    # later-half spectrum (decay tail colour)
    half = Xn[:, N // 2:]
    sp2 = np.abs(rfft(half * np.hanning(half.shape[1]), axis=1)) ** 2
    sp2 = sp2[:, 1:]
    sp2 /= np.maximum(sp2.sum(axis=1, keepdims=True), 1e-20)
    later = logbands(sp2, 32)

    cep = dct(full, type=2, norm="ortho", axis=1)[:, 1:17]

    centroid = (spec @ freq) / 8000
    bw = np.sqrt((spec @ (freq ** 2)) / 8000 ** 2 - centroid ** 2)
    cum = np.cumsum(spec, axis=1)
    roll = []
    for q in (.25, .5, .75, .85, .95):
        idx = (cum >= q).argmax(axis=1)
        roll.append(freq[np.clip(idx, 0, len(freq) - 1)] / 8000)
    roll = np.stack(roll, axis=1)
    lo = spec[:, : spec.shape[1] // 8].sum(axis=1)
    hi = spec[:, spec.shape[1] // 4:].sum(axis=1)
    ratio = np.log10((lo + 1e-9) / (hi + 1e-9))
    flat = np.exp(np.mean(np.log(spec + 1e-12), axis=1)) / np.mean(spec, axis=1)

    env = np.sqrt(np.mean(Xn.reshape(Xn.shape[0], 32, -1) ** 2, axis=2))
    env_n = env / np.maximum(env.sum(axis=1, keepdims=True), 1e-12)
    logenv = np.log10(env_n + 1e-8)
    pk = env.argmax(axis=1)
    # decay: slope from peak block to end, per row
    decay = np.empty(len(env))
    t = np.arange(32)
    for i in range(len(env)):
        seg = env[i, pk[i]:]
        decay[i] = np.polyfit(np.arange(seg.size), np.log(seg + 1e-4), 1)[0] if seg.size > 3 else 0.0

    ac1 = np.mean(Xn[:, :-1] * Xn[:, 1:], axis=1)
    ac16 = np.mean(Xn[:, :-16] * Xn[:, 16:], axis=1)
    rmsf = np.log10(rms[:, 0] + 1)

    scal = np.stack([centroid, bw, *roll.T, ratio, flat, decay, ac1, ac16, rmsf], axis=1)
    return np.concatenate([full, later, cep, logenv, scal], axis=1).astype(np.float32)


def load_real(root: Path):
    rows = list(csv.DictReader((root / "manifest.csv").open()))
    clips, d, sess, split = [], [], [], []
    for r in rows:
        c = np.fromfile(root / r["file"], dtype="<i2")
        c = c[:N] if c.size >= N else np.pad(c, (0, N - c.size))
        clips.append(c)
        d.append(float(r["dist_cm"]))
        sess.append(r["source_session"])
        split.append(r["split"])
    return np.array(clips), np.array(d), np.array(sess), np.array(split)


def get_synth(n, spread, feat_dim):
    cache = Path(f"synth_feats_{n}_{spread}.npz")
    if cache.exists():
        z = np.load(cache)
        log(f"synth cache hit: {cache}")
        return z["X"], z["d"]
    log(f"generating {n} synth clips (spread {spread})...")
    t0 = time.time()
    clips, d = synth.make_dataset(n, seed=1, spread=spread)
    X = batch_feats(clips)
    np.savez(cache, X=X, d=d.astype(np.float64))
    log(f"  synth features {X.shape} in {time.time()-t0:.1f}s")
    return X, d.astype(np.float64)


def r2(t, p):
    ss = float(np.sum((t - t.mean()) ** 2))
    return 1 - float(np.sum((t - p) ** 2)) / ss if ss > 0 else float("nan")


def mae(t, p):
    return float(np.mean(np.abs(t - p)))


def models():
    from sklearn.ensemble import GradientBoostingRegressor, HistGradientBoostingRegressor, RandomForestRegressor
    from sklearn.kernel_ridge import KernelRidge
    from sklearn.pipeline import make_pipeline
    from sklearn.preprocessing import StandardScaler
    return {
        "hgb": make_pipeline(StandardScaler(), HistGradientBoostingRegressor(
            max_iter=600, learning_rate=0.05, l2_regularization=1.0, random_state=0)),
        "rf": RandomForestRegressor(n_estimators=400, min_samples_leaf=3, random_state=0, n_jobs=-1),
        "krr": make_pipeline(StandardScaler(), KernelRidge(alpha=0.5, kernel="rbf", gamma=0.02)),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--synth", type=int, default=20000)
    ap.add_argument("--spread", type=float, default=1.3)
    a = ap.parse_args()

    t0 = time.time()
    clips, dr, sess, split = load_real(Path(a.data))
    Xr = batch_feats(clips)
    log(f"real {Xr.shape} in {time.time()-t0:.1f}s; sessions={sorted(set(sess.tolist()))}")
    Xs, ds = get_synth(a.synth, a.spread, Xr.shape[1]) if a.synth else (np.empty((0, Xr.shape[1])), np.array([]))

    M = models()
    report = {}

    def run(name, fit, tst, add):
        Xtr, ytr = Xr[fit], dr[fit]
        if add and len(ds):
            Xtr = np.vstack([Xtr, Xs]); ytr = np.concatenate([ytr, ds])
        log(f"\n--- {name} (train {len(ytr)}{' +synth' if add else ''}, test {len(tst)}) ---")
        res = {}
        for nm, m in M.items():
            tt = time.time()
            m.fit(Xtr, ytr)
            pr = np.clip(m.predict(Xr[tst]), 0, None)
            sc, er = r2(dr[tst], pr), mae(dr[tst], pr)
            res[nm] = {"r2": sc, "mae": er}
            log(f"  {nm:5} R2 {sc:+.3f}  MAE {er:.2f} cm   ({time.time()-tt:.1f}s)")
        report[name] = res
        Path("result.json").write_text(json.dumps(report, indent=2))  # incremental
        return max(v["r2"] for v in res.values())

    tr = np.flatnonzero(split == "train"); te = np.flatnonzero(split == "test")
    run("A_real", tr, te, False)
    run("A_real_synth", tr, te, True)
    for hold in sorted(set(sess.tolist())):
        fit = np.flatnonzero(sess != hold); tst = np.flatnonzero(sess == hold)
        run(f"B_loso_{hold}_real", fit, tst, False)
        run(f"B_loso_{hold}_synth", fit, tst, True)

    Path("result.json").write_text(json.dumps(report, indent=2))
    log("\nwrote result.json; total %.1fs" % (time.time() - t0))


if __name__ == "__main__":
    main()
