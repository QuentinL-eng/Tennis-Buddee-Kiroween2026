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
    labels_file: str = ""      # kind "csv_labeled": labels.txt next to the CSV, one label per hit in order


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
    Spec("room_labeled_22", "csv_labeled", "room-2026-10-29/session-2026-10-29T064954-racket.csv", "1.5", 0.5,
         ROBOT_PROOF, ["gyro x0.5 (firmware 1.5 read the gyro 2x high; same scale proof as the robot runs)",
                       "trimmed to 1.5 s before and 0.2 s after each of the 22 hits, segments 5000 samples apart"],
         "Indoor session, light hits, 22 hand-labelled strokes in order FH x4, SV x4, VO x3, BH x4, FH x4, VO x3 "
         "(labels.txt). IN-SAMPLE for the old shot-type rules (tuned on it): a regression check, not accuracy. "
         "The raw stream lost about 40% of the samples to BLE packet loss; those holes are real and kept.",
         labels_file="labels.txt"),
    Spec("taps_real_jolts", "tap_captures", "taps", "tapprobe (legacy)", 1.0,
         "no gyro in the captures: gyro set to 0 (low-g only, the tap detector's input)",
         ["kept the 45 of 69 captures that hold a jolt between 400 mg and 12 g at full rate (21 hold none, 2 are "
          "scratch tests, 1 is over 12 g)",
          "resampled from ~5.8 kHz to 1 kHz by the nearest sample to each ms",
          "laid out as single/double/triple gestures with synthetic rest padding (each capture's own first-20-sample "
          "mean), 200 ms between taps of a gesture and 800 ms between gestures",
          "gyro set to 0 and high-g copied from low-g: neither channel was captured"],
         "Real handle-tap jolts from the old tapprobe firmware (taps/), labelled by site, not gesture. The gesture "
         "pattern is SYNTHETIC; only the jolt shapes are real. tap_pattern lists the gesture each group was laid out "
         "as. It checks that real jolts survive 1 kHz and group right; it is not a labelled gesture session."),
    Spec("court_20261104_210141", "tbrec_windows", "real_sessions/raw/session-2026-11-04T210141-racket.tbrec", "1.9",
         1.0, "link.json: firmware 1.9, gyro4000dps=false (scale from the firmware flag, not robot-verified)",
         [], "45 impact windows from a court session, unlabelled."),
]


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_digest(path: Path) -> str:
    """SHA-256 of a source file, or for a folder of captures: of its sorted 'relative-path sha256' lines."""
    if path.is_file():
        return sha256(path)
    lines = "".join(f"{f.relative_to(path)} {sha256(f)}\n" for f in sorted(path.rglob("*.npz")))
    return hashlib.sha256(lines.encode()).hexdigest()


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


SEGMENT_PRE_S = 1.5    # kept before each labelled hit's high-g peak: the orientation filter settles in ~0.5 s
                       # (3.0 s was tried: identical strokes, so the extra data buys nothing)
SEGMENT_POST_S = 0.2   # kept after it: the analysis looks 60 ms past contact
SEGMENT_GAP = 5000     # samples of artificial hole between kept segments (not packet loss: trimmed away)
PEAK_G = 4.0           # a labelled hit = a high-g peak above this; peaks closer than PEAK_MERGE_S merge
PEAK_MERGE_S = 0.6


def import_csv_labeled(spec: Spec, path: Path, sc: core.Scales, q: Quantiser):
    """A labelled indoor session, trimmed to 1.5 s before and 0.2 s after each hit. Inside a segment the sample
    index is the original time in ms; segments are separated by SEGMENT_GAP missing samples. Returns messages,
    gaps, skipped and the labels as manifest entries."""
    rows = list(csv.reader(path.open()))[1:]
    labels = (path.parent / spec.labels_file).read_text().replace(",", " ").split()
    t = [float(r[0]) for r in rows]
    hg = [sum(float(x) ** 2 for x in r[7:10]) ** 0.5 for r in rows]
    peaks: list[int] = []
    for i, v in enumerate(hg):  # the old tools/shot_type_check.py rule
        if v > PEAK_G:
            if peaks and t[i] - t[peaks[-1]] < PEAK_MERGE_S:
                if v > hg[peaks[-1]]:
                    peaks[-1] = i
            else:
                peaks.append(i)
    if len(peaks) != len(labels):
        raise SystemExit(f"{path}: {len(peaks)} hits found but {len(labels)} labels")
    spans: list[list[float]] = []
    for pk in peaks:
        lo, hi = t[pk] - SEGMENT_PRE_S, t[pk] + SEGMENT_POST_S
        if spans and lo <= spans[-1][1]:
            spans[-1][1] = hi
        else:
            spans.append([lo, hi])
    peak_set = set(peaks)
    out, gaps = [], []
    block: list = []
    seq = 0
    total_missing = 0
    last_idx = -1
    peak_at: dict[int, int] = {}
    skipped = 0

    def flush():
        nonlocal block, seq
        if block:
            out.append(frame(p.RawBlock(seq=seq, first_sample=block[0][0], gaps_total=total_missing,
                                        accel_scale=sc.accel_mps2_per_count, gyro_scale=sc.gyro_rads_per_count,
                                        highg_scale=sc.highg_mps2_per_count, samples=[s for _, s in block])))
            seq += 1
            block = []

    for lo, hi in spans:
        flush()
        start = last_idx + 1 + (SEGMENT_GAP if last_idx >= 0 else 0)
        if last_idx >= 0:
            gaps.append({"at_sample": last_idx + 1, "missing_samples": SEGMENT_GAP})
            total_missing += SEGMENT_GAP
        base = start - round((lo - t[0]) * 1000.0)  # original ms -> index inside this segment
        prev = None
        for i, r in enumerate(rows):
            if not (lo <= t[i] <= hi):
                continue
            idx = base + round((t[i] - t[0]) * 1000.0)
            if prev is not None and idx <= prev:
                skipped += 1
                continue
            if prev is not None and idx != prev + 1:
                flush()
                gaps.append({"at_sample": prev + 1, "missing_samples": idx - prev - 1})
                total_missing += idx - prev - 1
            block.append((idx, q.sample(to_si(*map(float, r[1:10]), spec.gyro_factor))))
            if i in peak_set:
                peak_at[i] = idx
            if len(block) == PER_MESSAGE:
                flush()
            prev = idx
        last_idx = prev
    flush()
    entries = [{"at_sample": peak_at[pk], "label": lab} for pk, lab in zip(peaks, labels)]
    return out, gaps, skipped, entries


def _npy(raw: bytes):
    """Minimal .npy reader (little-endian ints only, which is all the tap captures use). Returns (shape, values)."""
    import ast
    hl = struct.unpack("<H", raw[8:10])[0]
    head = ast.literal_eval(raw[10:10 + hl].decode())
    fmt = {"<i2": "h", "<i4": "i", "<i8": "q"}[head["descr"]]
    body = raw[10 + hl:]
    return head["shape"], struct.unpack(f"<{len(body) // struct.calcsize(fmt)}{fmt}", body)


TAP_GROUPS = (1, 2, 3)   # captures are laid out as single, double, triple, single, ...
TAP_IN_GESTURE_MS = 200  # between taps of one gesture (under the 450 ms join gap)
TAP_BETWEEN_MS = 800     # between gestures (rest padding; over the 450 ms join gap)
TAP_PAD_MS = 300         # rest kept before the first and after the last capture of a gesture


def import_tap_captures(spec: Spec, folder: Path, sc: core.Scales, q: Quantiser):
    """Real tap jolts, laid out in a synthetic gesture pattern (there are no gesture recordings). Each capture
    (low-g only, ~5.8 kHz, 256 samples) is resampled to 1 kHz by taking the sample nearest each millisecond. Rest
    between captures is the capture's own first-20-sample mean, repeated: synthetic padding. Gyro is 0 and high-g
    copies low-g (neither channel was captured). Returns messages, gaps, skipped and the expected gesture list."""
    import zipfile
    files = sorted(folder.rglob("*.npz"))
    samples: list[list[float]] = []  # SI, one per ms
    expected: list[int] = []

    def rest(mg, ms):
        for _ in range(ms):
            samples.append([mg[0], mg[1], mg[2]])

    # Keep the captures that hold a tap at full rate: deviation over the trigger and under the ball-impact limit.
    # Of the 69: 21 hold no jolt at all (empty triggers, under 30 mg), 2 are scratch tests, 1 is over 12 g.
    def full_rate_dev(fp: Path) -> float:
        z = zipfile.ZipFile(fp)
        shape, mg = _npy(z.read("imu_mg.npy"))
        xyz = [mg[3 * j:3 * j + 3] for j in range(shape[0])]
        base = [sum(v[a] for v in xyz[:20]) / 20.0 for a in range(3)]
        return max(sum((v[a] - base[a]) ** 2 for a in range(3)) ** 0.5 for v in xyz)

    files = [f for f in files if core.config.TAP_TRIGGER_MG < full_rate_dev(f) < core.config.TAP_MAX_JOLT_MG]
    i = 0
    g = 0
    while i < len(files):
        n = min(TAP_GROUPS[g % len(TAP_GROUPS)], len(files) - i)
        g += 1
        for k in range(n):
            z = zipfile.ZipFile(files[i + k])
            shape, mg = _npy(z.read("imu_mg.npy"))
            _, us = _npy(z.read("imu_us.npy"))
            xyz = [mg[3 * j:3 * j + 3] for j in range(shape[0])]
            us = us[:len(xyz)]  # some captures carry more timestamps than samples: use the pairs that exist
            xyz = xyz[:len(us)]
            base = [sum(v[a] for v in xyz[:20]) / 20.0 for a in range(3)]
            rest(base, TAP_PAD_MS if k == 0 else TAP_IN_GESTURE_MS)
            t0, j = us[0], 0
            for ms in range(int((us[-1] - us[0]) // 1000) + 1):
                target = t0 + ms * 1000
                while j + 1 < len(us) and abs(us[j + 1] - target) <= abs(us[j] - target):
                    j += 1
                samples.append(list(xyz[j]))
        expected.append(n)
        rest(base, TAP_BETWEEN_MS)
        i += n
    out, block, seq = [], [], 0
    for idx, mg in enumerate(samples):
        a = [v / 1000.0 for v in mg]  # g
        block.append(q.sample([a[0] * G, a[1] * G, a[2] * G, 0.0, 0.0, 0.0, a[0] * G, a[1] * G, a[2] * G]))
        if len(block) == PER_MESSAGE:
            out.append(frame(p.RawBlock(seq=seq, first_sample=idx - PER_MESSAGE + 1, gaps_total=0,
                                        accel_scale=sc.accel_mps2_per_count, gyro_scale=sc.gyro_rads_per_count,
                                        highg_scale=sc.highg_mps2_per_count, samples=block)))
            seq += 1
            block = []
    if block:
        out.append(frame(p.RawBlock(seq=seq, first_sample=len(samples) - len(block), gaps_total=0,
                                    accel_scale=sc.accel_mps2_per_count, gyro_scale=sc.gyro_rads_per_count,
                                    highg_scale=sc.highg_mps2_per_count, samples=block)))
    return out, [], 0, expected


def run(source_root: Path) -> None:
    sc = core.scales_from_codes(core.config.ACCEL_FS_CODE, core.config.GYRO_FS_CODE, core.config.HIGHG_FS_CODE)
    for spec in SPECS:
        src = source_root / spec.source
        q = Quantiser(sc)
        labels = None
        tap_pattern = None
        if spec.kind == "csv_labeled":
            messages, gaps, skipped, labels = import_csv_labeled(spec, src, sc, q)
        elif spec.kind == "tap_captures":
            messages, gaps, skipped, tap_pattern = import_tap_captures(spec, src, sc, q)
        else:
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
            "derived_from": {"source": spec.source, "source_sha256": source_digest(src), "scale_proof": spec.proof,
                             "corrections": corrections, "clamped_values": q.clamped},
        }
        if labels:
            manifest["labels"] = labels
        if tap_pattern:
            manifest["tap_pattern"] = tap_pattern
        (FIXTURES / f"{spec.name}.manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
        print(f"{spec.name}: {len(messages)} messages, {data.stat().st_size} B, {len(gaps)} gaps, "
              f"{q.clamped} clamped, {skipped} dropped")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", type=Path, required=True)
    run(ap.parse_args().source.expanduser())
