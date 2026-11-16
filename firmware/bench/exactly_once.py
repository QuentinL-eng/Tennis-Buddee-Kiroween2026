"""Exactly-once bench test (firmware task 18; FW-16, FW-25, FW-36). One command, one person swinging:

    uv run --group bench python firmware/bench/exactly_once.py [--swing-seconds 20]

1. Connect, never acknowledge, and ask for hits: swing the racket into your palm a few times during the first
   `--swing-seconds`. Every shot the racket starts must keep coming back until acknowledged.
2. Send Reboot (the racket spills its RAM backlog to flash first), wait, reconnect.
3. Acknowledge everything and wait until the backlog is empty.

Passes when: every shot id of the boot is seen whole, ids have no holes (none lost), each re-sent copy is
byte-identical to the first, and the backlog is empty at the end (none left behind).
"""

from __future__ import annotations

import argparse
import asyncio
import hashlib
import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import cli  # noqa: E402

P = cli.P


class Recorder(cli.Session):
    """A Session that also fingerprints every whole copy of every shot (re-sends included)."""

    def __init__(self, ack: bool):
        super().__init__(ack=ack, out=None)
        self.copies: dict[int, list[str]] = {}

    def maybe_complete(self, shot_id: int) -> list[bytes]:
        p = self.pending.get(shot_id)
        s = p and p.get("summary")
        if s and len(p["chunks"]) >= s.window_chunks:
            raw = b"".join(p["chunks"][i].encode() for i in range(s.window_chunks))
            self.copies.setdefault(shot_id, []).append(hashlib.sha256(s.encode() + raw).hexdigest())
        return super().maybe_complete(shot_id)

    def print_hit(self, s, c0, samples) -> None:
        n = len(self.copies.get(s.shot_id, []))
        if n > 1:  # an expected re-send of an unacknowledged shot, not a new hit
            print(f"    re-sent {s.shot_id >> 16}.{s.shot_id & 0xFFFF} (copy {n}, not acked yet: expected)", flush=True)
            return
        super().print_hit(s, c0, samples)

    def on_shots(self, data: bytes) -> list[bytes]:
        msg = P.decode_any(bytes(data))
        if isinstance(msg, P.ShotSummary) and msg.shot_id in self.done:
            # a re-send of a finished shot: collect it again so its copy can be compared
            self.done.discard(msg.shot_id)
            self.resends += 1
        return super().on_shots(data)


async def phase(client_cls, dev, sess: Recorder, seconds: float, reboot: bool) -> P.Status:
    CHAR = cli.CHAR
    async with client_cls(dev) as cl:
        status = P.decode_any(bytes(await cl.read_gatt_char(CHAR["status"])))
        outq: asyncio.Queue[bytes] = asyncio.Queue()
        await cl.start_notify(CHAR["status"], lambda _c, d: sess.on_status(d))
        await cl.start_notify(CHAR["shots"], lambda _c, d: [outq.put_nowait(m) for m in sess.on_shots(d)])
        end = time.monotonic() + seconds
        next_tick = time.monotonic() + 5
        while time.monotonic() < end:
            if time.monotonic() >= next_tick:  # show it is alive, so nobody stops it early
                print(f"    ... {end - time.monotonic():.0f} s left in this step", flush=True)
                next_tick += 5
            for m in sess.requests():
                outq.put_nowait(m)
            while not outq.empty():
                await cl.write_gatt_char(CHAR["control"], outq.get_nowait(), response=True)
            await asyncio.sleep(0.05)
        status = P.decode_any(bytes(await cl.read_gatt_char(CHAR["status"])))
        if reboot:
            await cl.write_gatt_char(CHAR["control"], P.Reboot(seq=sess.next_seq()).encode(), response=True)
            await asyncio.sleep(0.5)
    return status


async def run(args) -> int:
    from bleak import BleakClient, BleakScanner

    async def find():
        return await BleakScanner.find_device_by_filter(
            lambda d, adv: P.GATT_SERVICE_UUID in [u.lower() for u in adv.service_uuids], timeout=20)

    dev = await find()
    if dev is None:
        print("racket not found")
        return 2
    sess = Recorder(ack=False)
    print(f"1/3 no acks: swing into your palm a few times now ({args.swing_seconds:.0f} s)", flush=True)
    await phase(BleakClient, dev, sess, args.swing_seconds, reboot=True)
    started = set(sess.copies) | set(sess.pending)
    print(f"    racket rebooting; shots seen so far: {sorted(f'{i >> 16}.{i & 0xFFFF}' for i in started)}", flush=True)
    await asyncio.sleep(8)
    print("2/3 reconnect and acknowledge everything", flush=True)
    dev = await find()
    if dev is None:
        print("FAIL racket did not come back")
        return 1
    sess.ack = True
    sess.done.clear()
    status = None
    for _ in range(12):  # until the backlog is empty (or 2 minutes)
        status = await phase(BleakClient, dev, sess, 10, reboot=False)
        if status.backlog_ram == 0 and status.backlog_flash == 0 and not sess.pending:
            break
    print("3/3 verdict", flush=True)
    problems = []
    if not sess.copies:
        problems.append("no shot was received at all (did you swing into your palm?)")
    by_boot: dict[int, list[int]] = {}
    for sid in sess.copies:
        by_boot.setdefault(sid >> 16, []).append(sid & 0xFFFF)
    for boot, ns in by_boot.items():
        holes = sorted(set(range(max(ns) + 1)) - set(ns))
        if holes:
            problems.append(f"boot {boot}: shots {holes} never arrived")
    for sid, hashes in sess.copies.items():
        if len(set(hashes)) != 1:
            problems.append(f"shot {sid >> 16}.{sid & 0xFFFF}: re-sent copies differ")
    if sess.pending:
        problems.append(f"incomplete shots: {sorted(sess.pending)}")
    if status is None or status.backlog_ram or status.backlog_flash:
        problems.append("backlog not empty at the end")
    for sid in sorted(sess.copies):
        print(f"    shot {sid >> 16}.{sid & 0xFFFF}: {len(sess.copies[sid])} whole copies, identical")
    for p in problems:
        print("FAIL", p)
    if not problems:
        print(f"PASS {len(sess.copies)} shots, each delivered whole, identical on every re-send, none lost, "
              f"backlog empty; reset reason after reboot: {status.reset_reason.name.lower()}")
    return 1 if problems else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--swing-seconds", type=float, default=20.0)
    return asyncio.run(run(ap.parse_args()))


if __name__ == "__main__":
    sys.exit(main())
