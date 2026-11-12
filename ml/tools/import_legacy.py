"""Convert legacy recordings into self-describing v2 fixtures (core design, "Fixtures"; principle 6).

Reads the source folder read-only. A recording is imported only with a written proof of its gyro scale.
Output per fixture in fixtures/:
  <name>.bin            u16-length-prefixed protocol v2 messages (RawBlock for continuous data, WindowChunk for windows)
  <name>.manifest.json  manifest with derived_from: source, SHA-256, scale proof, corrections, clamped count
Usage: python ml/tools/import_legacy.py --source "~/Projects/Hardware/Smart Racket Data"
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import struct
from dataclasses import dataclass, field
from pathlib import Path

import tb_core as core
import tb_proto as p

REPO = Path(__file__).resolve().parents[2]
FIXTURES = REPO / "fixtures"
G = 9.80665
PER_MESSAGE = 8  # samples per RawBlock / WindowChunk (protocol: max_count 8)
WINDOW = core.config.WINDOW_SAMPLES
ROBOT_PROOF = ("robot kinematics: IMU gyro / arm rate = 2.001 before the x0.5 fix "
               "(room-2026-10-29/results/alignment.csv); firmware 1.5 read the gyro 2x high")


@dataclass
class Spec:
    name: str
    kind: str              # "csv" (continuous) or "tbrec_windows"
    source: str            # relative to --source
    firmware: str
    gyro_factor: float     # applied here; 1.0 if the source is already right
    proof: str
    corrections: list[str] = field(default_factory=list)
    notes: str = ""


SPECS = [
    Spec("robot_static_074", "csv", "room-2026-10-29/runs_gyrofix/run074_E35E_IMU.csv", "1.5", 1.0, ROBOT_PROOF,
         ["gyro x0.5 already applied in the source (runs_gyrofix/README.txt)"],
         "Robot holding the racket still (path 'static_tip_up'). The pose name is the arm path, not a verified "
         "gravity direction: use for gravity convergence and no-false-hit checks only."),
    Spec("robot_air_forehand_fast_026", "csv", "room-2026-10-29/runs_gyrofix/run026_E35E_IMU.csv", "1.5", 1.0,
         ROBOT_PROOF, ["gyro x0.5 already applied in the source (runs_gyrofix/README.txt)"],
         "Robot air swing, no ball. Peak gyro ~0.4 rad/s: a slow pose move, not a real swing. Expect no impacts."),
    Spec("indoor_fh_8", "tbrec_windows", "indoor-2026-10-30-194536/session-2026-10-30T194536-racket.tbrec", "1.6", 0.5,
         "link.json: firmware 1.6 with gyro4000dps=true while the chip ran at +-2000 dps, so gyro read 2x high",
         ["gyro x0.5 (firmware 1.6 flagged +-4000 dps on a +-2000 dps chip)"],
         "8 impact windows; user labels: all forehands, medium-low pace, indoors (labels.csv)."),
    Spec("court_20261104_210141", "tbrec_windows", "real_sessions/raw/session-2026-11-04T210141-racket.tbrec", "1.9",
         1.0, "link.json: firmware 1.9, gyro4000dps=false (scale from the firmware flag, not robot-verified)",
         [], "45 impact windows from a court session, unlabelled."),
]


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class Quantiser:
    """Clamp SI values to what the v2 scales can carry, counting every clamp (the encoder quantises)."""

    def __init__(self, scales: core.Scales):
        self.limit = [32767 * s for s in (scales.accel_mps2_per_count, scales.gyro_rads_per_count,
                                          scales.highg_mps2_per_count)]
        self.clamped = 0
        self.by_group = [0, 0, 0]  # accel, gyro, high-g
        self.worst = [0.0, 0.0, 0.0]

    def sample(self, si: list[float]) -> p.Sample9:
        out = []
        for c, v in enumerate(si):
            lim = self.limit[c // 3]
            if abs(v) > lim:
                self.clamped += 1
                self.by_group[c // 3] += 1
                self.worst[c // 3] = max(self.worst[c // 3], abs(v))
                v = lim if v > 0 else -lim
            out.append(v)
        return p.Sample9(*out)


def to_si(ax, ay, az, gx, gy, gz, hx, hy, hz, gyro_factor: float) -> list[float]:
    return [ax * G, ay * G, az * G, gx * gyro_factor, gy * gyro_factor, gz * gyro_factor, hx * G, hy * G, hz * G]


def frame(msg) -> bytes:
    b = msg.encode()
    return struct.pack("<H", len(b)) + b


def import_csv(spec: Spec, path: Path, sc: core.Scales, q: Quantiser):
    rows = list(csv.reader(path.open()))[1:]
    t0 = float(rows[0][0])
    out, gaps, block, seq, prev, skipped = [], [], [], 0, None, 0
    total_missing = 0

    def flush():
        nonlocal block, seq
        if block:
            out.append(frame(p.RawBlock(seq=seq, first_sample=block[0][0], gaps_total=total_missing,
                                        accel_scale=sc.accel_mps2_per_count, gyro_scale=sc.gyro_rads_per_count,
                                        highg_scale=sc.highg_mps2_per_count, samples=[s for _, s in block])))
            seq += 1
            block = []

    for r in rows:
        idx = round((float(r[0]) - t0) * 1000.0)
        if prev is not None and idx <= prev:
            skipped += 1  # duplicate timestamp in the legacy stream
            continue
        if prev is not None and idx != prev + 1:
            flush()
            gaps.append({"at_sample": prev + 1, "missing_samples": idx - prev - 1})
            total_missing += idx - prev - 1
        block.append((idx, q.sample(to_si(*map(float, r[1:10]), spec.gyro_factor))))
        if len(block) == PER_MESSAGE:
            flush()
        prev = idx
    flush()
    return out, gaps, skipped


def import_tbrec_windows(spec: Spec, path: Path, sc: core.Scales, q: Quantiser):
    data = path.read_bytes()
    rec = struct.Struct("<d9f")
    n = len(data) // rec.size
    if len(data) % rec.size or n % WINDOW:
        raise SystemExit(f"{path}: {len(data)} bytes is not a whole number of {WINDOW}-sample windows")
    out, gaps = [], []
    for w in range(n // WINDOW):
        recs = [rec.unpack_from(data, (w * WINDOW + k) * rec.size) for k in range(WINDOW)]
        for k in range(1, WINDOW):  # windows must be contiguous 1 kHz: report any hole honestly
            step = round((recs[k][0] - recs[k - 1][0]) * 1000.0)
            if step != 1:
                gaps.append({"at_sample": w * WINDOW + k, "missing_samples": max(step - 1, 1)})
        for c in range(WINDOW // PER_MESSAGE):
            part = recs[c * PER_MESSAGE:(c + 1) * PER_MESSAGE]
            out.append(frame(p.WindowChunk(
                shot_id=w, index=c, first_sample=c * PER_MESSAGE, accel_scale=sc.accel_mps2_per_count,
                gyro_scale=sc.gyro_rads_per_count, highg_scale=sc.highg_mps2_per_count,
                samples=[q.sample(to_si(*r[1:], spec.gyro_factor)) for r in part])))
    return out, gaps, 0


def run(source_root: Path) -> None:
    sc = core.scales_from_codes(core.config.ACCEL_FS_CODE, core.config.GYRO_FS_CODE, core.config.HIGHG_FS_CODE)
    for spec in SPECS:
        src = source_root / spec.source
        q = Quantiser(sc)
        importer = import_csv if spec.kind == "csv" else import_tbrec_windows
        messages, gaps, skipped = importer(spec, src, sc, q)
        data = FIXTURES / f"{spec.name}.bin"
        data.write_bytes(b"".join(messages))
        corrections = list(spec.corrections)
        if spec.gyro_factor != 1.0:
            corrections = corrections or [f"gyro x{spec.gyro_factor}"]
        corrections.append("re-quantised to v2 sensor sensitivities (ADR 0004), <= 0.5 count error")
        if skipped:
            corrections.append(f"dropped {skipped} samples with a repeated or backwards timestamp")
        for g, (label, unit, div) in enumerate([("low-g accel", "g", G), ("gyro", "rad/s", 1.0), ("high-g", "g", G)]):
            if q.by_group[g]:
                corrections.append(
                    f"clamped {q.by_group[g]} {label} values (max {q.worst[g] / div:.3f} {unit}) to the real clip "
                    f"point {q.limit[g] / div:.3f} {unit}: the legacy app stored saturated readings at the nominal range")
        manifest = {
            "manifest_version": 1,
            "name": spec.name,
            "data_file": data.name,
            "data_sha256": sha256(data),
            "firmware_version": f"{spec.firmware} (legacy)",
            "protocol_version": p.MAJOR,
            "sample_rate_hz": core.config.SAMPLE_RATE_HZ,
            "scales": {"accel_range_g": core.config.ACCEL_RANGE_G, "gyro_range_dps": core.config.GYRO_RANGE_DPS,
                       "highg_range_g": core.config.HIGHG_RANGE_G},
            "sensor_to_racket": [list(core.config.DEFAULT_SENSOR_TO_RACKET[i:i + 3]) for i in (0, 3, 6)],
            "gaps": gaps,
            "device": "XIAO ESP32-C3 + LSM6DSV320X racket",
            "app_version": "legacy app (version not recorded)",
            "notes": spec.notes,
            "derived_from": {"source": spec.source, "source_sha256": sha256(src), "scale_proof": spec.proof,
                             "corrections": corrections, "clamped_values": q.clamped},
        }
        (FIXTURES / f"{spec.name}.manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
        print(f"{spec.name}: {len(messages)} messages, {data.stat().st_size} B, {len(gaps)} gaps, "
              f"{q.clamped} clamped, {skipped} dropped")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", type=Path, required=True)
    run(ap.parse_args().source.expanduser())
