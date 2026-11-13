"""Properties 4-6 of the firmware design: exactly-once delivery (FW-15, FW-16, FW-21, FW-25), corrupt records
(FW-22) and the strict fake flash (FW-24).

The racket is the real backlog.c + link_sm.c over the strict fake flash (pbt_shim.c), driven the way link_task.c
drives them. The app is a model of firmware/bench/cli.py: it reassembles each shot from its ShotSummary and
WindowChunks, de-duplicates by shot id, acks every whole copy (an ack may be lost), and re-requests missing chunks.

Allowed losses, by design (config.h RK_BACKLOG_SPILL_ABOVE): records still only in RAM when power is cut, and RAM
records at a planned reboot when flash has no free slot. Everything else must arrive.
"""

import hashlib
from collections import Counter, deque

import pytest
from hypothesis import event, given, note, strategies as st
from hypothesis.stateful import RuleBasedStateMachine, initialize, invariant, precondition, rule

import tb_proto as P

OK = 0                      # BACKLOG_OK / TB_COMMAND_RESULT_OK
RUNS: Counter = Counter()   # what the state machine actually exercised (read by hand: proof it is not vacuous)
MSG_MAX = 512


class Racket:
    """Thin Python handle on pbt_racket."""

    def __init__(self, fw, flash_slots: int, tx_cap: int):
        self.ffi, self.lib = fw
        self.r = self.lib.pbt_racket_new(flash_slots, tx_cap)
        self.buf = self.ffi.new(f"uint8_t[{MSG_MAX}]")

    def take(self) -> bytes | None:
        n = self.lib.pbt_racket_take_tx(self.r, self.buf, MSG_MAX)
        return bytes(self.ffi.buffer(self.buf, n)) if n else None

    def ids(self, which: str) -> set[int]:
        out = self.ffi.new("uint32_t[512]")
        n = getattr(self.lib, f"pbt_racket_{which}_ids")(self.r, out, 512)
        return {out[i] for i in range(n)}

    def stats(self) -> dict:
        s = self.ffi.new("uint32_t[7]")
        self.lib.pbt_racket_stats(self.r, s)
        return dict(zip(["ram", "flash", "flash_free", "flash_slots", "dropped", "crc_errors", "torn"], list(s)))

    def free(self):
        self.lib.pbt_racket_free(self.r)


class App:
    """cli.py's reassembly: one pending assembly per shot id, a copy = summary + every chunk."""

    def __init__(self):
        self.pending: dict[int, dict] = {}
        self.copies: dict[int, list[str]] = {}

    def receive(self, raw: bytes) -> int | None:
        """Process one message; returns the shot id when it completed a whole copy."""
        m = P.decode_any(raw)
        if isinstance(m, P.ShotSummary):
            self.pending[m.shot_id] = {"summary": raw, "chunks": {}, "n": m.window_chunks}
            return None
        if isinstance(m, P.WindowChunk):
            p = self.pending.get(m.shot_id)
            if p is None:
                return None  # a chunk of a shot whose summary this connection never saw
            p["chunks"][m.index] = raw
            if len(p["chunks"]) == p["n"]:
                body = p["summary"] + b"".join(p["chunks"][i] for i in range(p["n"]))
                self.copies.setdefault(m.shot_id, []).append(hashlib.sha256(body).hexdigest())
                del self.pending[m.shot_id]
                return m.shot_id
        return None

    def missing(self) -> list[tuple[int, list[int]]]:
        return [(sid, [i for i in range(p["n"]) if i not in p["chunks"]]) for sid, p in self.pending.items()]


class ExactlyOnce(RuleBasedStateMachine):
    fw = None  # set by the test below

    @initialize(flash_slots=st.integers(2, 10), tx_cap=st.integers(1, 64))
    def setup(self, flash_slots, tx_cap):
        self.racket = Racket(self.fw, flash_slots, tx_cap)
        self.app = App()
        self.air: deque[bytes] = deque()   # messages taken from the racket's queue before an ack, still in flight
        self.now, self.boot, self.n_in_boot, self.runs_since_boot = 1000, 1, 0, 0
        self.connected = False
        self.created: set[int] = set()
        self.acked: set[int] = set()        # the racket answered OK to these acks
        self.to_ack: list[int] = []         # whole copies the app has yet to ack
        self.at_risk: set[int] = set()
        note(f"flash_slots={flash_slots} tx_cap={tx_cap}")

    def teardown(self):
        if hasattr(self, "racket"):
            try:
                self.drain_everything()
            finally:
                self.racket.free()

    # ---- the racket side ----------------------------------------------------------------------------------------
    @rule()
    def hit(self):
        sid = (self.boot << 16) | self.n_in_boot
        self.n_in_boot += 1
        if self.racket.lib.pbt_racket_hit(self.racket.r, sid, sid) == OK:
            self.created.add(sid)

    @rule(ms=st.sampled_from([1, 5, 50, 500, 2100]), loops=st.integers(1, 20))
    def run(self, ms, loops):
        self.runs_since_boot += 1
        for _ in range(loops):
            self.now += ms
            self.racket.lib.pbt_racket_step(self.racket.r, self.now)

    # reboots only after some running since the last one; otherwise they crowd out deliveries, acks and resends
    @precondition(lambda self: self.runs_since_boot >= 6)
    @rule()
    def planned_reboot(self):
        st_ = self.racket.stats()
        if st_["flash_free"] < st_["ram"]:
            self.at_risk |= self.racket.ids("ram")  # no room to spill: the design allows the loss
        self.racket.lib.pbt_racket_planned_reboot(self.racket.r)
        self.restarted()

    @precondition(lambda self: self.runs_since_boot >= 6)
    @rule(bytes_=st.integers(0, 9000))
    def power_cut(self, bytes_):
        self.at_risk |= self.racket.ids("ram") - self.racket.ids("flash")
        self.racket.lib.pbt_racket_power_cut(self.racket.r, bytes_, self.now)
        self.restarted()

    def restarted(self):
        self.boot += 1
        self.n_in_boot = 0
        self.runs_since_boot = 0
        self.connected = False
        self.air.clear()
        self.app.pending.clear()
        self.to_ack.clear()

    # ---- the link and the app -----------------------------------------------------------------------------------
    @rule()
    def connect(self):
        if not self.connected:
            self.connected = True
            self.racket.lib.pbt_racket_connect(self.racket.r, True, self.now)

    @rule()
    def disconnect(self):
        if self.connected:
            self.connected = False
            self.racket.lib.pbt_racket_connect(self.racket.r, False, self.now)
            self.air.clear()               # messages in flight never arrive
            self.app.pending.clear()       # a new connection starts every assembly again
            self.to_ack.clear()

    @precondition(lambda self: self.connected)
    @rule(k=st.integers(1, 120))
    def deliver(self, k):
        for _ in range(k):
            from_air = bool(self.air)  # messages in `air` were queued before their ack; the rest are new
            raw = self.air.popleft() if from_air else self.racket.take()
            if raw is None:
                return
            sid = P.decode_any(raw).shot_id
            assert sid not in self.acked or from_air, f"shot {sid:#x} transmitted again after the racket accepted its ack"
            done = self.app.receive(raw)
            if done is not None:
                self.to_ack.append(done)

    @precondition(lambda self: self.connected and self.to_ack)
    @rule(lose=st.booleans())
    def ack(self, lose):
        sid = self.to_ack.pop(0)
        if lose:
            return  # the ack never reached the racket: it must send the shot again
        # whatever the racket already queued was sent before it heard this ack
        while (raw := self.racket.take()) is not None:
            self.air.append(raw)
        rc = self.racket.lib.pbt_racket_ack(self.racket.r, sid)
        if rc == OK:
            assert sid not in self.acked, f"shot {sid:#x} acknowledged twice"
            self.acked.add(sid)

    @precondition(lambda self: self.connected and self.app.pending)
    @rule()
    def request_missing(self):
        for sid, miss in self.app.missing():
            if miss:
                arr = self.racket.ffi.new("uint8_t[]", miss[:56])
                self.racket.lib.pbt_racket_request(self.racket.r, sid, arr, min(len(miss), 56))

    # ---- invariants ---------------------------------------------------------------------------------------------
    @invariant()
    def copies_identical(self):
        for sid, hashes in getattr(self, "app", App()).copies.items():
            assert len(set(hashes)) == 1, f"shot {sid:#x}: re-sent copies differ"

    @invariant()
    def nothing_lost_while_running(self):
        if not hasattr(self, "racket"):
            return
        waiting = self.racket.ids("ram") | self.racket.ids("flash")
        lost = self.created - self.acked - waiting - self.at_risk
        # a shot in flight or being spilled is still in RAM or flash, so anything else is gone
        assert not lost, f"shots {sorted(hex(s) for s in lost)} vanished: not acked, not waiting, never at risk"

    def drain_everything(self):
        """End of the run: connect and let the app take and ack everything; every created shot must be acked unless
        it was at risk."""
        self.connect()
        for _ in range(3000):
            self.now += 50
            self.racket.lib.pbt_racket_step(self.racket.r, self.now)
            self.deliver(10_000)
            while self.to_ack:
                self.ack(False)
            st_ = self.racket.stats()
            if st_["ram"] == 0 and st_["flash"] == 0 and not self.air:
                break
        lost = self.created - self.acked - self.at_risk
        RUNS.update({"runs": 1, "shots acked": len(self.acked), "boots": self.boot - 1, "at risk": len(self.at_risk),
                     "runs with a re-sent copy": any(len(h) > 1 for h in self.app.copies.values())})
        event(f"shots acked: {min(len(self.acked), 5)}{'+' if len(self.acked) >= 5 else ''}")  # not vacuous
        event(f"boots: {min(self.boot, 3)}{'+' if self.boot >= 3 else ''}")
        event(f"resent copies seen: {'yes' if any(len(h) > 1 for h in self.app.copies.values()) else 'no'}")
        assert not lost, f"never delivered: {sorted(hex(s) for s in lost)}; stats {self.racket.stats()}"


@pytest.fixture
def machine(fw):
    ExactlyOnce.fw = fw
    return ExactlyOnce


def test_exactly_once(machine):
    from hypothesis import settings
    from hypothesis.stateful import run_state_machine_as_test
    # 80 steps: enough for a lost ack, the 2 s resend and a second whole copy (40 never produced one)
    run_state_machine_as_test(machine, settings=settings(stateful_step_count=80))


# ---- Property 5: a corrupt record is skipped, never delivered (FW-22) ------------------------------------------
def deliveries(fw, n_shots, flip):
    """Hits with no link (each spills to flash), optionally flip one flash bit, reboot, deliver everything.
    Returns ({shot id: copy hash}, stats after the reboot)."""
    rk = Racket(fw, 8, 64)
    app = App()
    try:
        for s in range(n_shots):
            rk.lib.pbt_racket_hit(rk.r, (1 << 16) | s, (1 << 16) | s)
            for _ in range(200):
                rk.lib.pbt_racket_step(rk.r, 0)
        assert rk.stats()["ram"] == 0
        if flip is not None:
            off, bit = flip
            rk.lib.pbt_racket_flip_bit(rk.r, off % rk.lib.pbt_racket_flash_bytes(rk.r), bit)
        rk.lib.pbt_racket_planned_reboot(rk.r)
        after = rk.stats()
        rk.lib.pbt_racket_connect(rk.r, True, 0)
        for t in range(1, 2000):
            rk.lib.pbt_racket_step(rk.r, t)
            while (raw := rk.take()) is not None:
                if (sid := app.receive(raw)) is not None:
                    rk.lib.pbt_racket_ack(rk.r, sid)
            if rk.stats()["flash"] == 0:
                break
        return {sid: h[0] for sid, h in app.copies.items()}, after
    finally:
        rk.free()


@pytest.mark.xfail(strict=True, reason="docs/kiro/pbt-findings.md #2 and #3 (open): the record header is outside the "
                                       "CRC; a flipped magic/version/flag bit drops the record uncounted, a flipped "
                                       "shot_id bit blocks every later shot")
@given(n_shots=st.integers(1, 5), off=st.integers(0, 8 * 8192 - 1), bit=st.integers(0, 7))
def test_corrupt_record_skipped(fw, n_shots, off, bit):
    clean, _ = deliveries(fw, n_shots, None)
    assert len(clean) == n_shots
    got, after = deliveries(fw, n_shots, (off, bit))
    for sid, h in got.items():
        assert clean.get(sid) == h, f"shot {sid:#x} was delivered with corrupted content (flip at {off}, bit {bit})"
    if len(got) < n_shots:
        assert after["crc_errors"] + after["torn"] >= 1, "a record vanished without being counted"


# ---- Property 6: flash bits only clear between erases (FW-24) ---------------------------------------------------
ops = st.lists(st.one_of(
    st.tuples(st.just("w"), st.integers(0, 2 * 4096 - 64), st.binary(min_size=1, max_size=64)),
    st.tuples(st.just("e"), st.integers(0, 1), st.just(b""))), max_size=80)


@given(ops)
def test_storage_bits_only_clear(fw, ops):
    ffi, lib = fw
    f = lib.pbt_flash_new(2)
    model = bytearray(b"\xff" * 8192)
    out = ffi.new("uint8_t[8192]")
    try:
        for kind, a, data in ops:
            if kind == "e":
                assert lib.pbt_flash_erase(f, a) == 0
                model[a * 4096:(a + 1) * 4096] = b"\xff" * 4096
            else:
                one_page = a // 256 == (a + len(data) - 1) // 256  # FW-23: one page per write
                allowed = one_page and all(d & ~m & 0xFF == 0 for d, m in zip(data, model[a:a + len(data)]))
                rc = lib.pbt_flash_write(f, a, data, len(data))
                assert (rc == 0) == allowed, "a write succeeds exactly when it stays in one page and only clears bits"
                if allowed:
                    model[a:a + len(data)] = bytes(m & d for m, d in zip(model[a:a + len(data)], data))
            lib.pbt_flash_read(f, 0, out, 8192)
            assert bytes(ffi.buffer(out, 8192)) == bytes(model)
    finally:
        lib.pbt_flash_free(f)
