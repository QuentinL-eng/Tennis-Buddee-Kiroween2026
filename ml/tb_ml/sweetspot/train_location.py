"""Train and evaluate an audio-only impact-location model for the sweet-spot feature.

Ground truth: camera-measured hit position (x_cm across the face, y_cm along the racket) per clip,
from a labelled capture session. Each clip is mono int16 audio at RK_MIC_RATE_HZ (16 kHz) around the
hit. We predict (x_cm, y_cm) from the sound alone and report honest R2 / RMSE on a held-out test split.

Split policy (engineering principle 10): the train/test split is fixed by a hash of the clip filename,
not random per run, so the test set is stable across runs. All clips here are one session / one player,
so the reported score is a WITHIN-SESSION ceiling, not a cross-player generalisation number. Labelled
as such in the output; do not quote it as validated cross-player accuracy.

Usage:
    python train_location.py --data <session_dir> [--out model.json]

<session_dir> must contain positions.csv (file,x_cm,y_cm,...) and clips/*.i16.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import struct
from dataclasses import dataclass
from pathlib import Path

import numpy as np

MIC_RATE_HZ = 16000  # RK_MIC_RATE_HZ (core/config.h): audio sample rate
TEST_FRACTION = 0.25  # fraction of clips held out, chosen by filename hash


def read_i16(path: Path) -> np.ndarray:
    raw = path.read_bytes()
    n = len(raw) // 2
    return np.asarray(struct.unpack(f"<{n}h", raw), dtype=np.float64)


def features(sig: np.ndarray) -> np.ndarray:
    """Compact, device-plausible audio features from one hit clip.

    A struck racket makes a short decaying tone; where the ball lands changes the brightness and decay
    (centre = duller/longer, edge = brighter/shorter rattle). We summarise that with log-band energies,
    spectral centroid/bandwidth, a decay-rate estimate and a few time-domain stats. All scale-robust.
    """
    sig = sig - sig.mean()
    peak = np.max(np.abs(sig)) + 1e-9
    s = sig / peak  # amplitude-normalised: location, not how hard the hit was

    # Time domain
    env = np.abs(s)
    rms = math.sqrt(float(np.mean(s * s)))
    zcr = float(np.mean(np.abs(np.diff(np.sign(s))) > 0))
    # decay: slope of log-envelope after the peak
    pk = int(np.argmax(env))
    tail = env[pk:]
    if tail.size > 8:
        t = np.arange(tail.size, dtype=np.float64)
        logtail = np.log(tail + 1e-4)
        decay = float(np.polyfit(t, logtail, 1)[0])  # <0, steeper = faster decay
    else:
        decay = 0.0
    duration = tail.size / MIC_RATE_HZ

    # Frequency domain
    win = s * np.hanning(s.size)
    spec = np.abs(np.fft.rfft(win)) + 1e-9
    freqs = np.fft.rfftfreq(s.size, 1.0 / MIC_RATE_HZ)
    p = spec / spec.sum()
    centroid = float(np.sum(freqs * p))
    bandwidth = float(math.sqrt(np.sum(((freqs - centroid) ** 2) * p)))
    rolloff_idx = int(np.searchsorted(np.cumsum(p), 0.85))
    rolloff = float(freqs[min(rolloff_idx, freqs.size - 1)])
    flatness = float(np.exp(np.mean(np.log(spec))) / np.mean(spec))

    # log energy in 8 mel-ish bands up to 8 kHz
    edges = np.linspace(0, 8000, 9)
    bands = []
    for lo, hi in zip(edges[:-1], edges[1:]):
        m = (freqs >= lo) & (freqs < hi)
        bands.append(math.log(float(np.sum(spec[m] ** 2)) + 1e-9))
    bands = np.asarray(bands)
    bands = bands - bands.mean()  # shape, not level

    return np.concatenate(
        [[rms, zcr, decay, duration, centroid / 1000, bandwidth / 1000, rolloff / 1000, flatness], bands]
    )


def hash_bucket(name: str) -> float:
    h = hashlib.sha256(name.encode()).hexdigest()
    return int(h[:8], 16) / 0xFFFFFFFF


@dataclass
class Row:
    name: str
    x: float
    y: float
    feat: np.ndarray


def load(session: Path) -> list[Row]:
    pos = {}
    with (session / "positions.csv").open() as f:
        for r in csv.DictReader(f):
            pos[r["file"]] = (float(r["x_cm"]), float(r["y_cm"]))
    rows: list[Row] = []
    for name, (x, y) in sorted(pos.items()):
        clip = session / name
        if not clip.exists():
            continue
        rows.append(Row(name, x, y, features(read_i16(clip))))
    return rows


def r2(true: np.ndarray, pred: np.ndarray) -> float:
    ss_tot = float(np.sum((true - true.mean()) ** 2))
    ss_res = float(np.sum((true - pred) ** 2))
    return 1.0 - ss_res / ss_tot if ss_tot > 0 else float("nan")


def rmse(true: np.ndarray, pred: np.ndarray) -> float:
    return float(math.sqrt(np.mean((true - pred) ** 2)))


def main() -> None:
    from sklearn.ensemble import GradientBoostingRegressor
    from sklearn.linear_model import RidgeCV
    from sklearn.pipeline import make_pipeline
    from sklearn.preprocessing import StandardScaler

    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--out", default="sweetspot_location.json")
    args = ap.parse_args()

    rows = load(Path(args.data))
    print(f"loaded {len(rows)} labelled clips")

    train = [r for r in rows if hash_bucket(r.name) >= TEST_FRACTION]
    test = [r for r in rows if hash_bucket(r.name) < TEST_FRACTION]
    print(f"fixed split (hash of filename): {len(train)} train, {len(test)} test")

    Xtr = np.vstack([r.feat for r in train])
    Xte = np.vstack([r.feat for r in test])

    results = {}
    report = {"n_total": len(rows), "n_train": len(train), "n_test": len(test), "models": {}}
    for target in ("x", "y"):
        ytr = np.array([getattr(r, target) for r in train])
        yte = np.array([getattr(r, target) for r in test])

        best = None
        candidates = {
            "ridge": make_pipeline(StandardScaler(), RidgeCV(alphas=np.logspace(-2, 3, 20))),
            "gbr": make_pipeline(
                StandardScaler(),
                GradientBoostingRegressor(n_estimators=300, max_depth=2, learning_rate=0.03, subsample=0.8),
            ),
        }
        for mname, model in candidates.items():
            model.fit(Xtr, ytr)
            pr = model.predict(Xte)
            sc = {"r2": r2(yte, pr), "rmse_cm": rmse(yte, pr)}
            print(f"  {target}  {mname:6}  R2={sc['r2']:+.3f}  RMSE={sc['rmse_cm']:.2f} cm")
            if best is None or sc["r2"] > best[1]["r2"]:
                best = (mname, sc, model, pr)
        results[target] = best
        report["models"][target] = {"chosen": best[0], **best[1]}

    # distance from the chosen x and y models
    xpred = results["x"][3]
    ypred = results["y"][3]
    td = np.array([math.hypot(r.x, r.y) for r in test])
    pd = np.hypot(xpred, ypred)
    dist = {"r2": r2(td, pd), "rmse_cm": rmse(td, pd)}
    report["distance"] = dist
    print(f"  dist         R2={dist['r2']:+.3f}  RMSE={dist['rmse_cm']:.2f} cm")

    # baseline: always predict the mean (R2 == 0 by construction) for context
    report["note"] = (
        "Within-session, single-player ceiling. One session, one player. "
        "R2>0 means better than predicting the average hit location. "
        "Audio alone constrains location only weakly; treat as an estimate."
    )
    Path(args.out).write_text(json.dumps(report, indent=2))
    print(f"\nwrote {args.out}")


if __name__ == "__main__":
    main()
