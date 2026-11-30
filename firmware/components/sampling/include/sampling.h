/* Sampling (FW-8, FW-9): IMU FIFO words -> whole samples -> the SPSC ring, with running indices and gap counts.
 * The FIFO holds one word per sensor per time slot, each tagged with a 2-bit slot counter (TAG_CNT). A sample is
 * complete when the gyro, low-g and high-g words of one slot have all arrived. Indices come from the slot
 * counter, not from a clock, so a missing slot shows up as an index jump the pipeline treats as a gap:
 *   - a slot with a missing sensor word (partial) is dropped and counted;
 *   - a TAG_CNT jump of k slots means k - 1 slots were lost;
 *   - after a FIFO overrun the lost count is unknown to the FIFO, so the caller's clock (`now_index`) and the FIFO
 *     level fix the index: the words still in the FIFO are the newest level / 3 slots ending at the clock, and a
 *     read returns the oldest of them. The slot counter then corrects a clock that is one slot off. That gap is
 *     counted as an overrun, never hidden.
 *   - when the IMU is re-initialised (FW-5 recovery, a bench routine) its FIFO and slot counter restart: the
 *     hole is as long as the clock says and is counted as a gap (sampling_restart).
 * The clock is sampling_clock_t: the task ties the newest sample index to the MCU time at every read, so IMU and
 * MCU oscillator drift never add up; it also turns mic times into sample indices and indices into uptime.
 * This file is pure logic (host-tested); sampling_task.c is the ESP-IDF task around it. */
#ifndef SAMPLING_H
#define SAMPLING_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "extension.h"
#include "lsm6dsv320x.h"
#include "ringbuf.h"
#include "rk/config.h"
#include "rk/units.h"
#include "sample_ring.h"

typedef struct {
    uint32_t samples;      /* complete samples pushed (or refused by a full ring) */
    uint32_t gap_samples;  /* indices skipped: partial slots + lost slots + overrun estimates */
    uint32_t partial;      /* slots with a missing sensor word */
    uint32_t overruns;     /* FIFO overruns seen (FW-9: must stay 0) */
    uint32_t ring_full;    /* samples the ring refused (the pipeline was too slow) */
    uint32_t other_words;  /* words of other sensors (timestamp, config change, ...), ignored */
    uint32_t worst_read_us; /* longest FIFO read (FW-9), reported by the task */
} sampling_stats_t;

typedef struct {
    ringbuf_t *ring;
    ext_store_t *ext;  /* optional: every complete sample is also kept here, as raw counts, for the raw extension */
    rk_scales_t scales;
    bool started;      /* the first slot fixes index 0 */
    uint8_t slot_cnt;  /* TAG_CNT of the slot being assembled */
    bool phase_known;  /* `phase` is valid (a slot has been seen) */
    uint8_t phase;     /* (TAG_CNT - index) & 3 of every slot: constant while indices follow the true slots */
    uint32_t resync_floor; /* the lowest index the correction may move back to */
    bool restart;      /* the IMU restarted: the next words are placed by the clock alone (no slot-counter fix) */
    bool resync;       /* an overrun placed `index` by the clock; the next sensor word's TAG_CNT corrects it */
    uint8_t have;      /* bits: 1 gyro, 2 accel, 4 high-g */
    uint32_t index;    /* index of the slot being assembled */
    int16_t raw[9];    /* ax ay az gx gy gz hx hy hz */
    sampling_stats_t stats;
} sampling_t;

void sampling_init(sampling_t *s, ringbuf_t *ring, const rk_scales_t *scales);

/* Also keep every complete sample (raw counts, its index) in `store`. NULL = off (the default). */
void sampling_set_extension(sampling_t *s, ext_store_t *store);

/* Feed one FIFO read. `level` (words the FIFO held before the read, >= n) and `overrun` from lsm_fifo_read;
 * `now_index` = the caller's clock in samples since the first sample: the index of the newest slot the FIFO held
 * when `level` was read. `level` and `now_index` are only used after an overrun. */
void sampling_feed(sampling_t *s, const lsm_fifo_word_t *w, size_t n, size_t level, bool overrun, uint32_t now_index);

/* The index the next complete sample will get (used by the task's clock). */
uint32_t sampling_next_index(const sampling_t *s);

/* The IMU was re-initialised: its FIFO is empty again and its slot counter starts over, so the slot counter cannot
 * bridge the hole. The next words fed are placed by `level` and `now_index` as after an overrun, and the samples
 * missed meanwhile are counted in gap_samples (not as an overrun). A half-assembled slot is dropped as a partial. */
void sampling_restart(sampling_t *s);

/* ---- the sample clock: sample index <-> MCU time (microseconds since boot) ---- */
typedef struct {
    bool valid;      /* false until the first sample */
    int64_t us;      /* MCU time of the anchor */
    uint32_t index;  /* index of the newest sample the IMU had produced at `us` */
} sampling_clock_t;

/* After a FIFO read of `words_read` words that ended at `us`: `next_index` = sampling_next_index after feeding it,
 * `words_left` = words the read left in the FIFO (level - n; they are newer than everything read). No-op before the
 * first sample and for an empty read: with no new sample the old anchor is still the truth, and moving its time
 * forward would hide a hole (an IMU that stopped) from the clock. */
void sampling_clock_anchor(sampling_clock_t *c, int64_t us, uint32_t next_index, size_t words_read, size_t words_left);

/* The index of the newest sample at time `us` (0 before the first sample; never before the anchor's index). */
uint32_t sampling_clock_now(const sampling_clock_t *c, int64_t us);

/* The sample index at time `us`, which may be a little before the anchor (a mic event). False before the first
 * sample or when `us` is before sample 0. */
bool sampling_clock_index_at(const sampling_clock_t *c, int64_t us, uint32_t *index);

/* The uptime in ms of sample `index` (near the anchor, either side; indices wrap). False before the first sample. */
bool sampling_clock_uptime_ms_of(const sampling_clock_t *c, uint32_t index, uint32_t *uptime_ms);

#endif /* SAMPLING_H */
