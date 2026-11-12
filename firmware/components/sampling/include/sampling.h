/* Sampling (FW-8, FW-9): IMU FIFO words -> whole samples -> the SPSC ring, with running indices and gap counts.
 * The FIFO holds one word per sensor per time slot, each tagged with a 2-bit slot counter (TAG_CNT). A sample is
 * complete when the gyro, low-g and high-g words of one slot have all arrived. Indices come from the slot
 * counter, not from a clock, so a missing slot shows up as an index jump the pipeline treats as a gap:
 *   - a slot with a missing sensor word (partial) is dropped and counted;
 *   - a TAG_CNT jump of k slots means k - 1 slots were lost;
 *   - after a FIFO overrun the lost count is unknown to the FIFO, so the caller's clock (`now_index`) fixes the
 *     index; that gap is counted as an overrun, never hidden.
 * This file is pure logic (host-tested); sampling_task.c is the ESP-IDF task around it. */
#ifndef SAMPLING_H
#define SAMPLING_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "lsm6dsv320x.h"
#include "ringbuf.h"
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
    rk_scales_t scales;
    bool started;      /* the first slot fixes index 0 */
    uint8_t slot_cnt;  /* TAG_CNT of the slot being assembled */
    uint8_t have;      /* bits: 1 gyro, 2 accel, 4 high-g */
    uint32_t index;    /* index of the slot being assembled */
    int16_t raw[9];    /* ax ay az gx gy gz hx hy hz */
    sampling_stats_t stats;
} sampling_t;

void sampling_init(sampling_t *s, ringbuf_t *ring, const rk_scales_t *scales);

/* Feed one FIFO read. `overrun` from lsm_fifo_read; `now_index` = the caller's clock in samples since the first
 * sample (only used after an overrun). */
void sampling_feed(sampling_t *s, const lsm_fifo_word_t *w, size_t n, bool overrun, uint32_t now_index);

/* The index the next complete sample will get (used by the task's clock). */
uint32_t sampling_next_index(const sampling_t *s);

#endif /* SAMPLING_H */
