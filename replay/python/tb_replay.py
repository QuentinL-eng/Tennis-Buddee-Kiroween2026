"""Python fixture replay runner (format: replay/FORMAT.md)."""

from __future__ import annotations

import struct
import sys
from pathlib import Path
from typing import Iterator

import tb_core as core
import tb_proto as p


def hexf(x: float) -> str:
    return struct.pack(">f", x).hex()


def messages(path: Path) -> Iterator[object]:
    data = path.read_bytes()
    at = 0
    while at < len(data):
        (n,) = struct.unpack_from("<H", data, at)
        yield p.decode_any(data[at + 2:at + 2 + n])
        at += 2 + n


def replay(path: Path) -> list[str]:
    out: list[str] = []
    pipe: core.Pipeline | None = None
    scales: core.Scales | None = None
    shot = None
    for m in messages(path):
        sc = core.Scales(m.accel_scale, m.gyro_scale, m.highg_scale)
        if isinstance(m, p.WindowChunk) and m.shot_id != shot:
            shot, pipe, scales = m.shot_id, core.Pipeline(sc), sc
            out.append(f"window {shot}")
        elif pipe is None:
            pipe, scales = core.Pipeline(sc), sc
        if sc != scales:
            raise SystemExit(f"{path}: scales change inside one pipeline")
        for i, s in enumerate(m.samples):
            idx = m.first_sample + i
            ev = pipe.feed(idx, (s.ax, s.ay, s.az, s.gx, s.gy, s.gz, s.hx, s.hy, s.hz))
            if ev.orient_restarted:
                out.append(f"restart {idx}")
            if ev.impact:
                out.append(f"impact {ev.impact.sample_index} {ev.impact.detector} {hexf(ev.impact.jump_mps2)}")
            if ev.window_ready:
                w = pipe.window()
                out.append(f"ready {w.first_index} {w.missing} {w.saturation}")
            if ev.window_dropped:
                out.append(f"dropped {idx}")
            if ev.tap:
                out.append(f"tap {ev.tap.last_tap_index} {ev.tap.count}")
            if idx % 64 == 0:
                out.append("q " + str(idx) + " " + " ".join(hexf(v) for v in pipe.q))
    return out


if __name__ == "__main__":
    sys.stdout.write("".join(line + "\n" for line in replay(Path(sys.argv[1]))))
