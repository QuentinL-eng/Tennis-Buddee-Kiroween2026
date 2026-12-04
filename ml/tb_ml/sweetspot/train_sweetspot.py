"""Sweet-spot model on real clips, using the AMD-Lemonade repo's method (copied, not reinvented).

That repo does NOT predict x/y position. It predicts two easier things from ~32 ms of hit audio:
  1. sweet vs not-sweet  -- binary, class = (distance from sweet spot <= SWEET_RADIUS_CM cm)
  2. distance from the sweet spot in cm  -- a single scalar, scored by MAE

Features and models are copied from
  ml/runs/20261028-classical-ml/training_code/{features.py, classical_models.py, compare_models.py}
of QuentinL-eng/AMD-Lemonade-Smart-Racket. We run them on this session's real labelled clips
(labels.csv: file,dist_cm) with a fixed hashed split, and report the same metrics plus R2 on distance
so the two "accuracy" stories can be compared side by side.

Usage: python train_sweetspot.py --data <session_dir>
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import math
from pathlib import Path

import numpy as np
from scipy.fft import dct

from classical_models import (  # copied from the repo
    BoostedTrees,
    Forest,
    KernelRidge,
    Neighbors,
    Standardized,
    balanced_accuracy_score,
    confusion_matrix,
    mean_absolute_error,
)

SWEET_RADIUS_CM = 4.0  # repo synth.py: matches ShotMetrics.sweetSpotRadiusCm
N = 512  # fixed 32 ms window at 16 kHz (repo features.py)
TEST_FRACTION = 0.25


def audio_features(clip):
    """Copied verbatim from compare_models.py (the 'spectrum' + 'spectrum_envelope' features)."""
    raw = np.asarray(clip, dtype=np.float64)
    if raw.ndim != 1 or len(raw) < 192 or len(raw) % 32:
        raise ValueError("window must be 1-D, >=192 samples, divisible by 32")
    centered = raw - raw.mean()
    rms = np.sqrt(np.mean(centered ** 2))
    x = centered / max(rms, 1)

    def spectrum(segment, bands):
        nfft = 1 << (len(segment) - 1).bit_length()
        power = np.abs(np.fft.rfft(segment * np.hanning(len(segment)), n=nfft)) ** 2
        power = power[1:]
        power /= max(float(power.sum()), 1e-20)
        grouped = np.array([part.sum() for part in np.array_split(power, bands)])
        return np.log10(grouped + 1e-8), power

    full, power = spectrum(x, 64)
    later, _ = spectrum(x[len(x) // 2:], 32)
    cepstrum = dct(full, type=2, norm="ortho")[1:17]
    freq = np.fft.rfftfreq(2 * len(power), 1 / 16000)[1:]
    centroid = float(np.sum(freq * power)) / 8000
    bandwidth = float(np.sqrt(np.sum((freq / 8000 - centroid) ** 2 * power)))
    cumulative = np.cumsum(power)
    rolloffs = [float(freq[min(np.searchsorted(cumulative, p), len(freq) - 1)] / 8000) for p in (.5, .85, .95)]
    stats = [centroid, bandwidth, *rolloffs, float(np.sum(power ** 2)),
             float(np.mean(np.abs(np.diff(x)))), float(np.mean(x ** 4)),
             float(np.mean(np.abs(raw) >= 30000)), float(np.log10(rms + 1))]
    spectral = np.concatenate([full, later, cepstrum, stats]).astype(np.float32)
    env = np.sqrt(np.mean(x.reshape(32, -1) ** 2, axis=1))
    normalized_env = env / max(float(env.sum()), 1e-12)
    rich = np.concatenate([spectral, np.log10(normalized_env + 1e-8),
                           [np.mean(x[:-1] * x[1:]), np.mean(x[:-16] * x[16:])]]).astype(np.float32)
    return rich


def hash_bucket(name: str) -> float:
    return int(hashlib.sha256(name.encode()).hexdigest()[:8], 16) / 0xFFFFFFFF


def classification_metrics(actual, predicted):
    tn, fp, fn, tp = confusion_matrix(actual, predicted, labels=[0, 1]).ravel()
    return {"n": len(actual), "accuracy": float(np.mean(actual == predicted)),
            "balanced_accuracy": float(balanced_accuracy_score(actual, predicted)),
            "sweet_recall": float(tp / (tp + fn)) if (tp + fn) else float("nan"),
            "off_recall": float(tn / (tn + fp)) if (tn + fp) else float("nan"),
            "tp": int(tp), "tn": int(tn), "fp": int(fp), "fn": int(fn)}


def r2(true, pred):
    ss = float(np.sum((true - true.mean()) ** 2))
    return 1 - float(np.sum((true - pred) ** 2)) / ss if ss > 0 else float("nan")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    args = ap.parse_args()
    session = Path(args.data)

    dist = {}
    with (session / "labels.csv").open() as fh:
        for r in csv.DictReader(fh):
            dist[r["file"]] = float(r["dist_cm"])

    names, X, d = [], [], []
    for name in sorted(dist):
        clip = session / name
        if not clip.exists():
            continue
        c = np.fromfile(clip, dtype="<i2")
        if c.size < N:
            continue
        names.append(name)
        X.append(audio_features(c[:N]))
        d.append(dist[name])
    X = np.vstack(X)
    d = np.array(d)
    y = (d <= SWEET_RADIUS_CM).astype(int)
    print(f"{len(names)} clips, {X.shape[1]} features; sweet={int(y.sum())} not-sweet={int((1-y).sum())}")
    print(f"distance: min {d.min():.2f} max {d.max():.2f} median {np.median(d):.2f} cm")

    buckets = np.array([hash_bucket(n) for n in names])
    tr = np.flatnonzero(buckets >= TEST_FRACTION)
    te = np.flatnonzero(buckets < TEST_FRACTION)
    print(f"fixed hashed split: {len(tr)} train, {len(te)} test\n")

    classifiers = {
        "linear_ridge": Standardized(KernelRidge(alpha=1, classifier=True, linear=True)),
        "rbf_ridge": Standardized(KernelRidge(alpha=1, gamma=1, classifier=True)),
        "neighbors11": Standardized(Neighbors(k=11, classifier=True)),
        "random_forest": Forest(leaf=5, classifier=True),
        "boosted_trees": BoostedTrees(classifier=True),
    }
    print("=== sweet vs not-sweet (test) ===")
    best_c = None
    for nm, m in classifiers.items():
        m.fit(X[tr], y[tr])
        sc = classification_metrics(y[te], m.predict(X[te]))
        print(f"  {nm:14} acc {sc['accuracy']*100:5.1f}%  bal-acc {sc['balanced_accuracy']*100:5.1f}%"
              f"  (TP{sc['tp']} FP{sc['fp']} FN{sc['fn']} TN{sc['tn']})")
        if best_c is None or sc["balanced_accuracy"] > best_c:
            best_c = sc["balanced_accuracy"]
    maj = classification_metrics(y[te], np.full(len(te), int(y[tr].mean() > .5)))
    print(f"  {'majority-base':14} acc {maj['accuracy']*100:5.1f}%  bal-acc {maj['balanced_accuracy']*100:5.1f}%")

    regressors = {
        "linear_ridge": Standardized(KernelRidge(alpha=1, linear=True)),
        "rbf_ridge_a1": Standardized(KernelRidge(alpha=1)),
        "neighbors11": Standardized(Neighbors(k=11)),
        "random_forest": Forest(leaf=5),
        "boosted_trees": BoostedTrees(),
    }
    print("\n=== distance from sweet spot, cm (test) ===")
    for nm, m in regressors.items():
        m.fit(X[tr], d[tr])
        pr = np.clip(m.predict(X[te]), 0, None)
        print(f"  {nm:14} MAE {mean_absolute_error(d[te], pr):.2f} cm  R2 {r2(d[te], pr):+.3f}")
    base = float(np.median(d[tr]))
    print(f"  {'median-base':14} MAE {mean_absolute_error(d[te], np.full(len(te), base)):.2f} cm  R2 +0.000")


if __name__ == "__main__":
    main()
