"""Properties 1-3 of the firmware design: ring buffer and sampling indices and gap counts (FW-8, FW-9).

The sampling test drives the real sampling.c with a model of the real IMU FIFO: one slot per ms (gyro, low-g and
high-g word, any order, tagged with TAG_CNT = slot & 3), 511 words deep, oldest word dropped and OVR_LATCHED set when
full; the reader takes at most RK_SAMPLING_MAX_WORDS (96) per read, every 4 ms plus random stalls (flash erases);
`now_index` is an exact clock: the newest slot the FIFO holds. Every word carries its true slot number in its data,
so each pushed sample can be checked against the truth.
"""

from collections import deque

import pytest
from hypothesis import event, given, strategies as st

FIFO_WORDS = 511
MAX_READ = 96          # RK_SAMPLING_MAX_WORDS
TAGS = (0x01, 0x02, 0x1D)  # gyro, accel, high-g (LSM_TAG_*)


# ---- Property 3: the ring is a FIFO that never invents or loses an accepted item -----------------------------------
@given(cap_log2=st.integers(1, 6), ops=st.lists(st.one_of(st.integers(0, 2**32 - 1), st.none()), max_size=300))
def test_ring_fifo(fw, cap_log2, ops):
    ffi, lib = fw
    r = lib.pbt_ring_new(1 << cap_log2)
    try:
        model, refused, out = deque(), 0, ffi.new("uint32_t *")
        for op in ops:
            if op is None:
                got = lib.pbt_ring_pop(r, out)
                assert got == bool(model)
                if got:
                    assert out[0] == model.popleft()
            else:
                ok = lib.pbt_ring_push(r, op)
                assert ok == (len(model) < (1 << cap_log2)), "a push succeeds exactly when the ring has room"
                model.append(op) if ok else None
                refused += not ok
            assert lib.pbt_ring_count(r) == len(model)
        assert lib.pbt_ring_dropped(r) == refused
    finally:
        lib.pbt_ring_free(r)


# ---- FIFO model -----------------------------------------------------------------------------------------------------
def word(sensor_tag: int, slot: int, cnt: int) -> bytes:
    v = (slot & 0x7FFF).to_bytes(2, "little")
    return bytes([(sensor_tag << 3) | ((cnt & 3) << 1)]) + v * 3


class Fifo:
    def __init__(self, order_seed: int):
        self.q: deque[bytes] = deque()
        self.latch = False
        self.newest = -1
        self.seed = order_seed
        self.cnt_base = 0  # TAG_CNT counts slots since the IMU was last initialised

    def produce(self, slot: int, drop: set[int]):
        order = sorted(TAGS, key=lambda t: hash((self.seed, slot, t)))  # any order within a slot
        for t in order:
            if (slot, t) in drop:
                continue
            if len(self.q) == FIFO_WORDS:
                self.q.popleft()
                self.latch = True
            self.q.append(word(t, slot, slot - self.cnt_base))
        self.newest = slot

    def reinit(self, next_slot: int):
        """lsm_init: the FIFO is emptied, the overrun latch cleared, and the slot counter starts again."""
        self.q.clear()
        self.latch = False
        self.cnt_base = next_slot

    def read(self):
        """One lsm_fifo_read: (words, n, level before the read, overrun)."""
        overrun, self.latch = self.latch, False
        level = len(self.q)
        take = min(level, MAX_READ)
        return b"".join(self.q.popleft() for _ in range(take)), take, level, overrun


def run_stream(fw, n_slots, stalls, drop, order_seed, restarts=None, ring_cap=4096):
    """Feed sampling.c the FIFO reads of n_slots ms. Returns (pushed [(index, ax, gx, hx)], stats).
    `restarts` {slot: dead ms}: the IMU stops after that slot, produces nothing for that long, and is then
    re-initialised (FW-5 recovery); the reader keeps reading (empty reads) meanwhile."""
    ffi, lib = fw
    s = lib.pbt_sampler_new(ring_cap)
    fifo, pushed, t = Fifo(order_seed), [], 0
    idx, ax, gx, hx = (ffi.new(f"{ty}[{ring_cap}]") for ty in ("uint32_t", "int32_t", "int32_t", "int32_t"))
    next_read = 4
    dead_until = -1
    for slot in range(n_slots):
        if slot > dead_until:
            fifo.produce(slot, drop)
        elif slot == dead_until:
            fifo.reinit(slot + 1)
            lib.pbt_sampler_restart(s)
        if restarts and slot in restarts and slot > dead_until:
            dead_until = slot + restarts[slot]
        t += 1
        if t >= next_read:
            data, n, level, overrun = fifo.read()
            lib.pbt_sampler_feed(s, data, n, level, overrun, max(fifo.newest, 0))
            k = lib.pbt_sampler_drain(s, idx, ax, gx, hx, ring_cap)
            pushed += [(idx[i], ax[i], gx[i], hx[i]) for i in range(k)]
            next_read = t + 4 + stalls.get(slot, 0)
    while fifo.q:  # the reader catches up at the end
        data, n, level, overrun = fifo.read()
        lib.pbt_sampler_feed(s, data, n, level, overrun, max(fifo.newest, 0))
        k = lib.pbt_sampler_drain(s, idx, ax, gx, hx, ring_cap)
        pushed += [(idx[i], ax[i], gx[i], hx[i]) for i in range(k)]
    st_ = ffi.new("uint32_t[7]")
    lib.pbt_sampler_stats(s, st_)
    lib.pbt_sampler_free(s)
    return pushed, dict(zip(["samples", "gaps", "partial", "overruns", "ring_full", "other", "next"], list(st_)))


streams = st.fixed_dictionaries({
    "n_slots": st.integers(10, 1500),
    "stalls": st.dictionaries(st.integers(0, 1500), st.one_of(st.integers(1, 60), st.integers(100, 400)), max_size=4),
    "drop": st.sets(st.tuples(st.integers(0, 1500), st.sampled_from(TAGS)), max_size=6),
    "order_seed": st.integers(0, 2**16),
})


no_overflow = streams.filter(lambda c: all(v < 150 for v in c["stalls"].values()))
overflow = streams.filter(lambda c: any(v >= 175 for v in c["stalls"].values()))


def describe(case):
    big = any(v >= 170 for v in case["stalls"].values())  # 511 words = 170 slots: a longer stall overflows the FIFO
    event("FIFO overflow" if big else ("dropped words" if case["drop"] else "clean"))


# ---- Property 1: indices never go backwards -------------------------------------------------------------------------
@given(streams)
def test_indices_increase(fw, case):
    describe(case)
    pushed, _ = run_stream(fw, **case)
    ids = [p[0] for p in pushed]
    assert all(b > a for a, b in zip(ids, ids[1:]))


# ---- Property 2: gap count equals missing samples ------------------------------------------------------------------
@given(streams)
def test_gaps_equal_missing(fw, case):
    """Every index below next_index is a pushed sample or a counted gap (the ring here is never full), and every
    pushed sample is whole: its three words came from one true slot."""
    describe(case)
    pushed, st_ = run_stream(fw, **case)
    assert st_["ring_full"] == 0
    assert st_["samples"] == len(pushed)
    assert st_["samples"] + st_["gaps"] == st_["next"]
    for i, a, g, h in pushed:
        assert a == g == h, f"sample {i} glued words of slots {a}, {g}, {h}"


def check_true_slots(fw, case):
    pushed, st_ = run_stream(fw, **case)
    if not pushed:
        return
    offset = pushed[0][0] - pushed[0][1]
    wrong = [(i, a) for i, a, _, _ in pushed if i - a != offset]
    assert not wrong, f"{len(wrong)} samples with the wrong index, first (index, true slot) = {wrong[0]}; stats {st_}"
    true_missing = (pushed[-1][1] - pushed[0][1] + 1) - len(pushed)
    counted = st_["gaps"] - pushed[0][0]  # gaps before the first pushed sample are its leading offset
    assert counted >= true_missing


@given(no_overflow)
def test_indices_match_true_slots(fw, case):
    """The index of every pushed sample is its true slot (timestamps are index / 1 kHz) when the FIFO never
    overflows, with dropped words, any word order and stalls the FIFO can absorb."""
    describe(case)
    check_true_slots(fw, case)


@given(overflow)
def test_indices_match_true_slots_after_overrun(fw, case):
    """The same after a FIFO overrun (docs/kiro/pbt-findings.md #1, fixed): the batch is placed by the FIFO level,
    not by the 96 words one read returns."""
    describe(case)
    check_true_slots(fw, case)


# ---- the IMU is re-initialised mid-stream (FW-5): the hole is a counted gap, later indices are still true slots ----
restarted = st.fixed_dictionaries({
    "n_slots": st.integers(200, 1500),
    "stalls": st.dictionaries(st.integers(0, 1500), st.integers(1, 60), max_size=4),
    "drop": st.just(set()),  # with no slot-counter phase after a restart, placement is as good as the FIFO level
    "order_seed": st.integers(0, 2**16),
    "restarts": st.dictionaries(st.integers(20, 1400), st.integers(1, 300), min_size=1, max_size=3),
})


@given(restarted)
def test_indices_match_true_slots_after_imu_restart(fw, case):
    pushed, st_ = run_stream(fw, **case)
    event(f"restarts that left samples after them: {sum(1 for r in case['restarts'] if any(p[1] > r for p in pushed))}")
    assert st_["overruns"] == 0, "a restart is not a FIFO overrun"
    if not pushed:
        return
    offset = pushed[0][0] - pushed[0][1]
    wrong = [(i, a) for i, a, _, _ in pushed if i - a != offset]
    assert not wrong, f"{len(wrong)} samples with the wrong index, first (index, true slot) = {wrong[0]}; stats {st_}"
    true_missing = (pushed[-1][1] - pushed[0][1] + 1) - len(pushed)
    assert st_["gaps"] - pushed[0][0] >= true_missing, "the hole must be counted"
    ids = [p[0] for p in pushed]
    assert all(b > a for a, b in zip(ids, ids[1:]))
