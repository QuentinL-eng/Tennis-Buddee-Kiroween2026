"""Middle-out raw extension bench (capture task 2b; CAP-37, CAP-39, CAP-40, CAP-41). One command, one person swinging:

    uv run --group bench python firmware/bench/extension_span.py [--seconds 120]

Connects, sets raw_debug mode, acknowledges every shot and keeps every RawBlock. Swing into your palm every few
seconds (3 s or more apart gives the extension time to grow). It reports, for every shot, how many milliseconds of
data you have before and after the impact (the acked 448-sample window gives 384 before and 64 after; the extension
adds to that), how many samples the racket gave up on (RawBlock.gaps_total), and checks that no shot was lost.

A shot's place in the raw stream is found by content: the window's impact sample equals one raw sample exactly (the
same counts times the same scales), so the protocol needs no extra field. Needs `--group bench` (bleak).
"""

from __future__ import annotations

import argparse
import asyncio
import pathlib
import statistics
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import cli  # noqa: E402

P = cli.P
PRE, POST = 384, 64  # the acked window: samples before and after the impact (core/include/rk/config.h)


def key(s) -> tuple:
    return (s.ax, s.ay, s.az, s.gx, s.gy, s.gz, s.hx, s.hy, s.hz)


class Collector(cli.Session):
    """A Session that also keeps the whole window of each shot and every raw block."""

    def __init__(self):
        super().__init__(ack=True, out=None)
        self.windows: dict[int, tuple[int, list]] = {}  # shot id -> (impact index in window, samples)
        self.raw: dict[int, tuple] = {}                 # absolute sample index -> sample key
        self.raw_blocks = 0
        self.raw_samples = 0
        self.raw_duplicates = 0
        self.gaps_total = 0

    def print_hit(self, s, c0, samples) -> None:
        self.windows[s.shot_id] = (s.impact_index, [key(x) for x in samples])
        print(f"HIT {s.shot_id >> 16}.{s.shot_id & 0xFFFF}", flush=True)

    def on_shots(self, data: bytes) -> list[bytes]:
        msg = P.decode_any(bytes(data))
        if not isinstance(msg, P.RawBlock):
            return super().on_shots(data)
        self.raw_blocks += 1
        self.gaps_total = max(self.gaps_total, msg.gaps_total)
        for k, x in enumerate(msg.samples):
            idx = msg.first_sample + k
            if idx in self.raw:
                self.raw_duplicates += 1
            self.raw[idx] = key(x)
            self.raw_samples += 1
        return []


def locate(raw: dict[int, tuple], window: tuple[int, list]) -> int | None:
    """Absolute sample index of the window's impact sample, found by content. None if it is not in the raw stream
    (or not unambiguous)."""
    impact, samples = window
    cands = [i for i, k in raw.items() if k == samples[impact]]
    good = [i for i in cands if all(raw.get(i + d) in (None, samples[impact + d]) for d in (-2, -1, 1, 2))]
    return good[0] if len(good) == 1 else None


def span(raw: dict[int, tuple], i0: int) -> tuple[int, int]:
    """Milliseconds (= samples at 1 kHz) of data without a hole before and after the impact: the acked window plus
    every raw sample that joins it. `before` counts the samples below the impact, `after` those from it upward."""
    have = set(raw) | set(range(i0 - PRE, i0 + POST))
    lo = i0
    while lo - 1 in have:
        lo -= 1
    hi = i0
    while hi + 1 in have:
        hi += 1
    return i0 - lo, hi - i0 + 1


def report(c: Collector) -> list[str]:
    """Prints the result; returns the problems (empty = pass)."""
    rows = []
    for sid in sorted(c.windows):
        i0 = locate(c.raw, c.windows[sid])
        rows.append((sid, i0, *(span(c.raw, i0) if i0 is not None else (PRE, POST))))
    for sid, i0, b, a in rows:
        where = "not found in the raw stream, window only" if i0 is None else f"at sample {i0}"
        print(f"    shot {sid >> 16}.{sid & 0xFFFF}: {b:5d} ms before, {a:5d} ms after  ({where})")
    found = [r for r in rows if r[1] is not None]
    if found:
        print(f"    median {statistics.median(r[2] for r in found):.0f} ms before, "
              f"{statistics.median(r[3] for r in found):.0f} ms after  (the acked window alone: {PRE} / {POST})")
    problems: list[str] = []
    if c.raw:
        lo, hi = min(c.raw), max(c.raw)
        print(f"    raw stream: {c.raw_blocks} blocks, {c.raw_samples} samples ({c.raw_duplicates} sent twice), "
              f"{100.0 * len(c.raw) / (hi - lo + 1):.1f}% of samples {lo}..{hi} present; "
              f"the racket gave up on {c.gaps_total} samples")
    else:
        problems.append("no raw block arrived: is the racket in raw_debug mode?")
    by_boot: dict[int, list[int]] = {}
    for sid in c.windows:
        by_boot.setdefault(sid >> 16, []).append(sid & 0xFFFF)
    for boot, ns in by_boot.items():
        holes = sorted(set(range(max(ns) + 1)) - set(ns))
        if holes:
            problems.append(f"boot {boot}: shots {holes} never arrived")
    if c.pending:
        problems.append(f"incomplete shots: {sorted(c.pending)}")
    if not c.windows:
        problems.append("no shot at all (swing into your palm)")
    return problems


async def run(args) -> int:
    from bleak import BleakClient, BleakScanner

    dev = await BleakScanner.find_device_by_filter(
        lambda d, adv: P.GATT_SERVICE_UUID in [u.lower() for u in adv.service_uuids], timeout=20)
    if dev is None:
        print("racket not found")
        return 2
    c = Collector()
    outq: asyncio.Queue[bytes] = asyncio.Queue()
    async with BleakClient(dev) as cl:
        print(f"connected, MTU {cl.mtu_size}; raw_debug on; swing into your palm every few seconds "
              f"({args.seconds:.0f} s)", flush=True)
        P.check_compatible(P.decode_any(bytes(await cl.read_gatt_char(cli.CHAR["status"]))))
        await cl.start_notify(cli.CHAR["status"], lambda _c, d: c.on_status(d))
        await cl.start_notify(cli.CHAR["shots"], lambda _c, d: [outq.put_nowait(m) for m in c.on_shots(d)])
        seq = c.next_seq()
        await cl.write_gatt_char(cli.CHAR["control"], P.SetMode(seq=seq, mode=P.Mode.RAW_DEBUG).encode(), response=True)
        end = time.monotonic() + args.seconds
        while time.monotonic() < end:
            for m in c.requests():
                outq.put_nowait(m)
            while not outq.empty():
                await cl.write_gatt_char(cli.CHAR["control"], outq.get_nowait(), response=True)
            await asyncio.sleep(0.02)
        await asyncio.sleep(1.0)
        resp = c.responses.get(seq)
    print("verdict", flush=True)
    problems = report(c)
    if resp is None or resp.result != P.CommandResult.OK:
        problems.append(f"SetMode raw_debug answered {resp.result.name.lower() if resp else 'nothing'}")
    for p in problems:
        print("FAIL", p)
    if not problems:
        print(f"PASS {len(c.windows)} shots whole and acked; raw extension measured above")
    return 1 if problems else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--seconds", type=float, default=120.0)
    return asyncio.run(run(ap.parse_args()))


if __name__ == "__main__":
    sys.exit(main())
