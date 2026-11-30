"""Bench client for the racket over BLE (firmware tasks 17, 18, 24). Acts as a minimal app: finds the racket by the
generated service UUID, checks the protocol version, sets the time, shows hits live, re-assembles every window,
acknowledges each shot once, and reports the pose stream rate.

    uv run --group bench python firmware/bench/cli.py [--seconds 60] [--no-ack] [--json out.jsonl]

Every hit is printed once, even when the racket re-sends it (de-duplicated by shot id). Exit code 0 when the
protocol check passed and every started shot was received whole.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "protocol" / "generated" / "python"))
import tb_proto as P  # noqa: E402

CHAR = {name: uuid for name, (uuid, _props) in P.GATT_CHARACTERISTICS.items()}
REQUEST_AFTER_S = 1.0  # missing chunks this long after the last one: ask for them


class Session:
    def __init__(self, ack: bool, out: pathlib.Path | None):
        self.ack, self.out = ack, out
        self.seq = 0
        self.pending: dict[int, dict] = {}  # shot id -> {"summary", "chunks", "last"}
        self.done: set[int] = set()
        self.poses: list[float] = []
        self.responses: dict[int, P.CommandResponse] = {}
        self.status: P.Status | None = None
        self.resends = 0

    def next_seq(self) -> int:
        self.seq = (self.seq + 1) & 0xFF
        return self.seq

    # ---- notifications --------------------------------------------------------------------------------------
    def on_shots(self, data: bytes) -> list[bytes]:
        """Returns control messages to send (acks, chunk requests)."""
        msg = P.decode_any(bytes(data))
        if isinstance(msg, P.TapEvent):
            print(f"TAP x{int(msg.gesture)} {msg.side.name.lower()}  ({msg.gesture.name.lower()}, id {msg.tap_id})", flush=True)
            return []
        if isinstance(msg, P.ShotSummary):
            if msg.shot_id in self.done:
                self.resends += 1
                return [P.AckShot(seq=self.next_seq(), shot_id=msg.shot_id).encode()] if self.ack else []
            self.pending.setdefault(msg.shot_id, {"chunks": {}})
            self.pending[msg.shot_id].update(summary=msg, last=time.monotonic())
            return []
        if isinstance(msg, P.WindowChunk):
            p = self.pending.get(msg.shot_id)
            if p is None:
                return []  # a chunk of a finished (or never-announced) shot
            p["chunks"][msg.index] = msg
            p["last"] = time.monotonic()
            return self.maybe_complete(msg.shot_id)
        return []

    def maybe_complete(self, shot_id: int) -> list[bytes]:
        p = self.pending[shot_id]
        s: P.ShotSummary | None = p.get("summary")
        if s is None or len(p["chunks"]) < s.window_chunks:
            return []
        samples = [x for i in range(s.window_chunks) for x in p["chunks"][i].samples]
        assert len(samples) == s.window_samples, (len(samples), s.window_samples)
        self.done.add(shot_id)
        del self.pending[shot_id]
        self.print_hit(s, p["chunks"][0], samples)
        return [P.AckShot(seq=self.next_seq(), shot_id=shot_id).encode()] if self.ack else []

    def print_hit(self, s: P.ShotSummary, c0: P.WindowChunk, samples: list) -> None:
        when = (time.strftime("%H:%M:%S", time.localtime(s.time.unix_ms / 1000))
                if isinstance(s.time, P.ShotSummaryTimeWallClock) else f"+{s.time.uptime_ms / 1000:.1f}s since boot")
        k = s.impact_index
        # the generated decoder already applied the chunk's scales: samples are SI (m/s2)
        peak_g = max(x.hx ** 2 + x.hy ** 2 + x.hz ** 2 for x in samples[max(0, k - 5):k + 5]) ** 0.5 / 9.80665
        sat = [n for n, f in (("accel", s.accel_saturated), ("gyro", s.gyro_saturated), ("high-g", s.highg_saturated))
               if f]
        print(f"HIT {s.shot_id >> 16}.{s.shot_id & 0xFFFF}  {when}  {s.detector.name.lower()}  peak {peak_g:.0f} g"
              f"  saturated: {', '.join(sat) or 'none'}  gap: {s.window_gap}"
              f"  {self.describe(s.analysis)}", flush=True)
        if self.out:
            with self.out.open("a") as f:
                f.write(json.dumps({"shot_id": s.shot_id, "time": vars(s.time), "detector": s.detector.name,
                                    "units": "SI sensor frame: m/s2, rad/s, m/s2 (high-g)",
                                    "samples": [[x.ax, x.ay, x.az, x.gx, x.gy, x.gz, x.hx, x.hy, x.hz] for x in samples],
                                    "scales": [c0.accel_scale, c0.gyro_scale, c0.highg_scale]}) + "\n")

    @staticmethod
    def describe(a) -> str:
        """The racket's own shot analysis; ball numbers and location are estimates with no ground truth."""
        if not isinstance(a, P.ShotSummaryAnalysisAvailable):
            return "analysis: not_available"
        return (f"{a.stroke.name.lower()} {a.spin_type.name.lower()}  swing {a.swing_speed * 3.6:.0f} km/h"
                f"  ball ~{a.ball_speed * 3.6:.0f} km/h (est.)  face {a.face_angle * 57.2958:+.0f}°"
                f"  path {a.swing_path * 57.2958:+.0f}°")

    def requests(self) -> list[bytes]:
        """Chunk requests for shots that stalled with chunks missing."""
        out, now = [], time.monotonic()
        for sid, p in self.pending.items():
            s = p.get("summary")
            if s is None or now - p["last"] < REQUEST_AFTER_S:
                continue
            missing = [i for i in range(s.window_chunks) if i not in p["chunks"]]
            if missing:
                out.append(P.RequestChunks(seq=self.next_seq(), shot_id=sid, chunks=missing[:56]).encode())
                p["last"] = now
        return out

    def on_status(self, data: bytes) -> None:
        msg = P.decode_any(bytes(data))
        if isinstance(msg, P.Status):
            self.status = msg
        elif isinstance(msg, P.CommandResponse):
            self.responses[msg.seq] = msg
        elif isinstance(msg, P.CrashLog):
            print("crash log:", msg.entry)

    def on_pose(self, data: bytes) -> None:
        P.decode_any(bytes(data))  # decodes, or raises: a malformed pose is a bug
        self.poses.append(time.monotonic())


async def run(args) -> int:
    from bleak import BleakClient, BleakScanner  # bench group only; Session above is tested without it

    print(f"scanning for {P.GATT_SERVICE_UUID} ...", flush=True)
    dev = await BleakScanner.find_device_by_filter(
        lambda d, adv: P.GATT_SERVICE_UUID in [u.lower() for u in adv.service_uuids], timeout=args.scan)
    if dev is None:
        print("racket not found")
        return 2
    sess = Session(ack=not args.no_ack, out=args.json)
    async with BleakClient(dev) as cl:
        print(f"connected to {dev.name} ({dev.address}), MTU {cl.mtu_size}", flush=True)
        status = P.decode_any(bytes(await cl.read_gatt_char(CHAR["status"])))
        P.check_compatible(status)
        print(f"firmware {status.fw_major}.{status.fw_minor}.{status.fw_patch}, protocol {status.protocol_major}."
              f"{status.protocol_minor}, reset reason {status.reset_reason.name.lower()}, imu ok {status.imu_ok},"
              f" mic ok {status.mic_ok}, backlog {status.backlog_ram} RAM + {status.backlog_flash} flash", flush=True)
        outq: asyncio.Queue[bytes] = asyncio.Queue()

        def shots_cb(_c, d):
            for m in sess.on_shots(d):
                outq.put_nowait(m)

        await cl.start_notify(CHAR["status"], lambda _c, d: sess.on_status(d))
        await cl.start_notify(CHAR["pose"], lambda _c, d: sess.on_pose(d))
        seq = sess.next_seq()
        await cl.write_gatt_char(CHAR["control"], P.SetTime(seq=seq, unix_ms=int(time.time() * 1000)).encode(),
                                 response=True)
        await cl.start_notify(CHAR["shots"], shots_cb)  # subscribing to shots starts delivery
        end = time.monotonic() + args.seconds
        while time.monotonic() < end:
            for m in sess.requests():
                outq.put_nowait(m)
            while not outq.empty():
                await cl.write_gatt_char(CHAR["control"], outq.get_nowait(), response=True)
            await asyncio.sleep(0.05)
        await asyncio.sleep(0.5)
        set_time = sess.responses.get(seq)
    recent = [t for t in sess.poses if t > end - 10]
    print(f"--- {len(sess.done)} shots whole, {len(sess.pending)} incomplete, {sess.resends} re-sends seen;"
          f" pose {len(recent) / 10:.1f} Hz (last 10 s); SetTime -> "
          f"{set_time.result.name.lower() if set_time else 'no response'}")
    return 0 if not sess.pending and set_time is not None and set_time.result == P.CommandResult.OK else 1


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--seconds", type=float, default=60.0)
    ap.add_argument("--scan", type=float, default=15.0, help="scan timeout (s)")
    ap.add_argument("--no-ack", action="store_true", help="never acknowledge (the racket keeps re-sending)")
    ap.add_argument("--json", type=pathlib.Path, help="append each whole shot as one JSON line")
    return asyncio.run(run(ap.parse_args()))


if __name__ == "__main__":
    sys.exit(main())
