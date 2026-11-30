"""Write (or --check) protocol/tests/vectors.json: golden bytes + decoded values for every message (P-10).

Values are built here by hand, encoded with the generated Python binding, decoded again, and stored in a
canonical JSON form (u64 as strings, enums and variant cases by schema name, floats as float32 values).
The C, Swift and TS conformance tests must decode the same bytes to the same values.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import tb_proto as p
from tb_protogen.load import load_file
from tb_protogen.model import Field, Schema, build

HERE = Path(__file__).resolve().parent
VECTORS = HERE / "vectors.json"
SCHEMA = HERE.parent / "racket.proto.yaml"

G = 9.80665
# Real window scales = datasheet sensitivities (ADR 0004), not range / 32767.
ACCEL = 0.488e-3 * G                          # +-16 g, m/s2 per count
GYRO = 70e-3 * 0.017453292519943295           # +-2000 dps, rad/s per count
HIGHG = 10.417e-3 * G                         # +-320 g, m/s2 per count


def sample(raw: list[int], sc=(ACCEL, GYRO, HIGHG)) -> p.Sample9:
    s = [p._si(r, sc[i // 3]) for i, r in enumerate(raw)]
    return p.Sample9(*s)


def values() -> list[tuple[str, object]]:
    full = [sample([i * 100 - 400, -i, 32767 - i, i, -32768 + i, 7, i * 3, -i * 3, 0]) for i in range(8)]
    return [
        ("shot_wall_clock_sweet", p.ShotSummary(
            shot_id=1, time=p.ShotSummaryTimeWallClock(unix_ms=1762900000123), detector=p.Detector.HIGHG_JUMP,
            analysis=p.ShotSummaryAnalysisAvailable(
                stroke=p.StrokeType.FOREHAND, spin_type=p.SpinType.TOPSPIN, swing_speed=31.42, ball_speed=38.9,
                ball_spin=251.3, face_angle=0.3491, swing_path=-0.12, impact_along=0.0123, impact_across=-0.0045),
            sweet=p.ShotSummarySweetAvailable(is_sweet=True, toward_frame=42, loudness=-3.5), sample_rate=1000,
            window_samples=448, impact_index=384, window_chunks=56, config_crc=0x1234ABCD, compute_us=812)),
        ("shot_boot_relative_extremes", p.ShotSummary(
            shot_id=0xFFFFFFFF, time=p.ShotSummaryTimeBootRelative(uptime_ms=0xFFFFFFFF),
            detector=p.Detector.MIC_CONFIRMED,
            analysis=p.ShotSummaryAnalysisAvailable(
                stroke=p.StrokeType.UNKNOWN, spin_type=p.SpinType.UNKNOWN, swing_speed=-327.68, ball_speed=327.67,
                ball_spin=-3276.8, face_angle=-3.2768, swing_path=3.2767, impact_along=-3.2768,
                impact_across=3.2767),
            accel_saturated=True, gyro_saturated=True,
            highg_saturated=True, mic_clipped=True, sweet=p.ShotSummarySweetNotAvailable(), sample_rate=65535,
            window_samples=0, impact_index=65535, window_chunks=255, window_gap=True, config_crc=0,
            compute_us=0xFFFFFFFF)),
        ("shot_not_analysed", p.ShotSummary(
            shot_id=0x00020005, time=p.ShotSummaryTimeBootRelative(uptime_ms=61234),
            detector=p.Detector.HIGHG_JUMP, analysis=p.ShotSummaryAnalysisNotAvailable(),
            highg_saturated=True, sweet=p.ShotSummarySweetNotAvailable(), sample_rate=1000, window_samples=448,
            impact_index=384, window_chunks=56, config_crc=0xCAFEF00D, compute_us=95)),
        ("chunk_full", p.WindowChunk(shot_id=7, index=0, first_sample=0, accel_scale=ACCEL, gyro_scale=GYRO,
                                     highg_scale=HIGHG, samples=full)),
        ("chunk_empty_last", p.WindowChunk(shot_id=7, index=55, first_sample=440, accel_scale=ACCEL,
                                           gyro_scale=GYRO, highg_scale=HIGHG, samples=[])),
        ("raw_block", p.RawBlock(seq=9, first_sample=123456, gaps_total=2, accel_scale=ACCEL, gyro_scale=GYRO,
                                 highg_scale=HIGHG, samples=full[:3])),
        ("tap_triple", p.TapEvent(tap_id=3, gesture=p.TapGesture.TRIPLE, side=p.TapSide.EDGE, uptime_ms=90210)),
        ("pose", p.Pose(seq=65535, uptime_ms=5000, q=[p._si(r, 1 / 32767) for r in (32767, 0, -32767, 12345)])),
        ("status_fitted", p.Status(
            fw_major=2, fw_minor=0, fw_patch=1, protocol_major=2, protocol_minor=0, core_version=0x000100,
            mode=p.Mode.PRODUCTION, reset_reason=p.ResetReason.BROWNOUT, uptime_ms=123456, time_set=True,
            battery=p.StatusBatteryFitted(voltage=3.912), imu_ok=True, imu_reinit_count=1, mic_ok=True,
            accel_full_scale=32767 * ACCEL, gyro_full_scale=32767 * GYRO, highg_full_scale=32767 * HIGHG,
            sample_gap_count=3,
            fifo_overrun_count=0, worst_fifo_latency_us=410, backlog_ram=4, backlog_flash=117, backlog_dropped=0,
            backlog_crc_errors=1, last_compute_us=812, ble_queue_depth=2, ble_queue_max=16, config_crc=0x1234ABCD,
            crash_log_available=True)),
        ("status_not_fitted", p.Status(mode=p.Mode.RAW_DEBUG, reset_reason=p.ResetReason.UNKNOWN,
                                       battery=p.StatusBatteryNotFitted(), sample_gap_count=0xFFFFFFFF)),
        ("command_response", p.CommandResponse(seq=255, command_id=0x41, result=p.CommandResult.STORAGE_ERROR)),
        ("crash_log_empty", p.CrashLog(entry=p.CrashLogEntryEmpty())),
        ("crash_log_record", p.CrashLog(entry=p.CrashLogEntryRecord(
            reason=p.ResetReason.TASK_WATCHDOG, task_name=list(b"pipeline".ljust(16, b"\0")), pc=0x42001234,
            uptime_ms=600000, boot_count=17))),
        ("set_time", p.SetTime(seq=1, unix_ms=1762900000123)),
        ("set_time_max", p.SetTime(seq=2, unix_ms=2**64 - 1)),
        ("set_shot_config_default", p.SetShotConfig(
            seq=3, config_version=1,
            sensor_to_racket=[p._si(r, 1 / 32767) for r in (0, -32767, 0, -32767, 0, 0, 0, 0, -32767)],
            handedness=p.Handedness.LEFT, racket_length=0.686, sweet_spot_distance=0.48, swing_radius=1.15,
            swing_radius_provenance=p.Provenance.ASSUMED, gyro_bias=[0.0012, -0.0007, 0.0],
            accel_bias=[0.02, -0.015, 0.031])),
        ("set_mode", p.SetMode(seq=4, mode=p.Mode.RAW_DEBUG)),
        ("ack_shot", p.AckShot(seq=5, shot_id=0xDEADBEEF)),
        ("request_chunks", p.RequestChunks(seq=6, shot_id=7, chunks=[3, 17, 55])),
        ("request_chunks_none", p.RequestChunks(seq=7, shot_id=8, chunks=[])),
        ("read_crash_log", p.ReadCrashLog(seq=8)),
        ("reboot", p.Reboot(seq=9)),
    ]


def canonical(schema: Schema, fields: list[Field], obj) -> dict:
    out = {}
    for f in fields:
        v = getattr(obj, f.name)
        out[f.name] = [one(schema, f, x) for x in v] if f.is_array else one(schema, f, v)
    return out


def one(schema: Schema, f: Field, v):
    if f.kind == "variant":
        case = next(c for c in f.cases if c.name == v.CASE)
        return {"case": case.name, **canonical(schema, case.fields, v)}
    if f.kind == "struct":
        return canonical(schema, schema.struct(f.type).fields, v)
    if f.kind == "enum":
        return v.name.lower()
    if f.type == "u64":
        return str(v)
    return v


def build_vectors() -> list[dict]:
    raw, sha = load_file(SCHEMA)
    schema = build(raw, sha)
    msgs = {m.name: m for m in schema.messages}
    vectors = []
    for name, obj in values():
        b = obj.encode()
        decoded = type(obj).decode(b)
        vectors.append({"name": name, "message": type(obj).__name__, "hex": b.hex(),
                        "value": canonical(schema, msgs[type(obj).__name__].fields, decoded)})
    missing = set(msgs) - {v["message"] for v in vectors}
    if missing:
        raise SystemExit(f"no vector for: {sorted(missing)}")
    return vectors


def render() -> str:
    return json.dumps({"schema_sha256": p.SCHEMA_SHA256, "vectors": build_vectors()}, indent=1) + "\n"


def main(argv: list[str]) -> int:
    text = render()
    if "--check" in argv:
        if not VECTORS.exists() or VECTORS.read_text() != text:
            print("protocol/tests/vectors.json is stale: run `make vectors`", file=sys.stderr)
            return 1
        print(f"vectors up to date ({len(json.loads(text)['vectors'])})")
        return 0
    VECTORS.write_text(text)
    print(f"wrote {VECTORS}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
