"""Evaluate the sweet-spot model on the AMD-Lemonade repo's full reviewed dataset (274 real clips,
2 sessions), using the repo's own train/validation/test split and its copied feature+model code.

Reports, on the repo's held-out TEST split:
  - sweet vs not-sweet: accuracy, balanced accuracy, recalls
  - distance from sweet spot: MAE, R2
and a CROSS-SESSION check (train on one session, test on the other) as the honest generalisation number.

Method copied from ml/runs/20261028-classical-ml/training_code of QuentinL-eng/AMD-Lemonade-Smart-Racket.
Usage: python eval_repo_dataset.py --data <dir with manifest.csv + clips/>
"""

from __future__ import annotations

import argparse
import csv
import numpy as np
from pathlib import Path
from scipy.fft import dct

from classical_models import (
    BoostedTrees, Forest, KernelRidge, Neighbors, Standardized,
    balanced_accuracy_score, confusion_matrix, mean_absolute_error,
)

SWEET = 4.0
N = 512


def audio_features(clip):
    raw = np.asarray(clip, dtype=np.float64)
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
    later, _ = spectrum(x[len(x) // 2:], 32)
    cep = dct(full, type=2, norm="ortho")[1:17]
    freq = np.fft.rfftfreq(2 * len(power), 1 / 16000)[1:]
    centroid = float(np.sum(freq * power)) / 8000
    bw = float(np.sqrt(np.sum((freq / 8000 - centroid) ** 2 * power)))
    cum = np.cumsum(power)
    roll = [float(freq[min(np.searchsorted(cum, p), len(freq) - 1)] / 8000) for p in (.5, .85, .95)]
    stats = [centroid, bw, *roll, float(np.sum(power ** 2)), float(np.mean(np.abs(np.diff(x)))),
             float(np.mean(x ** 4)), float(np.mean(np.abs(raw) >= 30000)), float(np.log10(rms + 1))]
    spectral = np.concatenate([full, later, cep, stats]).astype(np.float32)
    env = np.sqrt(np.mean(x.reshape(32, -1) ** 2, axis=1))
    env = env / max(float(env.sum()), 1e-12)
    return np.concatenate([spectral, np.log10(env + 1e-8),
                           [np.mean(x[:-1] * x[1:]), np.mean(x[:-16] * x[16:])]]).astype(np.float32)


def cmetrics(a, p):
    tn, fp, fn, tp = confusion_matrix(a, p, labels=[0, 1]).ravel()
    return {"acc": float(np.mean(a == p)), "bal": float(balanced_accuracy_score(a, p)),
            "sweet_rec": float(tp / (tp + fn)) if (tp + fn) else float("nan"),
            "off_rec": float(tn / (tn + fp)) if (tn + fp) else float("nan"),
            "tp": int(tp), "fp": int(fp), "fn": int(fn), "tn": int(tn)}


def r2(t, p):
    ss = float(np.sum((t - t.mean()) ** 2))
    return 1 - float(np.sum((t - p) ** 2)) / ss if ss > 0 else float("nan")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    a = ap.parse_args()
    root = Path(a.data)
    rows = list(csv.DictReader((root / "manifest.csv").open()))
    X, d, split, sess = [], [], [], []
    for r in rows:
        c = np.fromfile(root / r["file"], dtype="<i2")
        X.append(audio_features(c[:N]))
        d.append(float(r["dist_cm"]))
        split.append(r["split"])
        sess.append(r["source_session"])
    X = np.vstack(X); d = np.array(d); split = np.array(split); sess = np.array(sess)
    y = (d <= SWEET).astype(int)
    print(f"{len(rows)} clips  sweet={int(y.sum())} not-sweet={int((1-y).sum())}  "
          f"dist {d.min():.1f}-{d.max():.1f} cm  sessions={sorted(set(sess))}")
    tr = np.flatnonzero(split == "train"); te = np.flatnonzero(split == "test")
    print(f"repo split: {len(tr)} train, {int((split=='validation').sum())} val, {len(te)} test\n")

    clf = {"linear_ridge": Standardized(KernelRidge(alpha=1, classifier=True, linear=True)),
           "rbf_ridge": Standardized(KernelRidge(alpha=1, gamma=1, classifier=True)),
           "neighbors11": Standardized(Neighbors(k=11, classifier=True)),
           "random_forest": Forest(leaf=5, classifier=True),
           "boosted_trees": BoostedTrees(classifier=True)}
    print("=== sweet vs not-sweet (repo TEST split) ===")
    for nm, m in clf.items():
        m.fit(X[tr], y[tr]); s = cmetrics(y[te], m.predict(X[te]))
        print(f"  {nm:14} acc {s['acc']*100:5.1f}%  bal-acc {s['bal']*100:5.1f}%  "
              f"sweet-rec {s['sweet_rec']*100:4.0f}%  off-rec {s['off_rec']*100:4.0f}%")
    maj = cmetrics(y[te], np.full(len(te), int(y[tr].mean() > .5)))
    print(f"  {'majority-base':14} acc {maj['acc']*100:5.1f}%  bal-acc {maj['bal']*100:5.1f}%")

    reg = {"linear_ridge": Standardized(KernelRidge(alpha=1, linear=True)),
           "rbf_ridge_a1": Standardized(KernelRidge(alpha=1)),
           "neighbors11": Standardized(Neighbors(k=11)),
           "random_forest": Forest(leaf=5),
           "boosted_trees": BoostedTrees()}
    print("\n=== distance from sweet spot, cm (repo TEST split) ===")
    for nm, m in reg.items():
        m.fit(X[tr], d[tr]); pr = np.clip(m.predict(X[te]), 0, None)
        print(f"  {nm:14} MAE {mean_absolute_error(d[te], pr):.2f} cm  R2 {r2(d[te], pr):+.3f}")
    base = float(np.median(d[tr]))
    print(f"  {'median-base':14} MAE {mean_absolute_error(d[te], np.full(len(te), base)):.2f} cm  R2 +0.000")

    print("\n=== CROSS-SESSION (train one session, test the other) ===")
    for hold in sorted(set(sess)):
        fit = np.flatnonzero(sess != hold); tst = np.flatnonzero(sess == hold)
        cm = Forest(leaf=5, classifier=True).fit(X[fit], y[fit])
        s = cmetrics(y[tst], cm.predict(X[tst]))
        rm = Standardized(KernelRidge(alpha=1)).fit(X[fit], d[fit])
        pr = np.clip(rm.predict(X[tst]), 0, None)
        print(f"  test on {hold:28} bal-acc {s['bal']*100:5.1f}%  dist MAE {mean_absolute_error(d[tst], pr):.2f} cm  R2 {r2(d[tst], pr):+.3f}")


if __name__ == "__main__":
    main()
