/* Sampling logic. See sampling.h. */
#include "sampling.h"

#include <string.h>

#define HAVE_GYRO 1u
#define HAVE_ACCEL 2u
#define HAVE_HIGHG 4u
#define HAVE_ALL (HAVE_GYRO | HAVE_ACCEL | HAVE_HIGHG)

void sampling_init(sampling_t *s, ringbuf_t *ring, const rk_scales_t *scales)
{
    memset(s, 0, sizeof *s);
    s->ring = ring;
    s->scales = *scales;
}

void sampling_set_extension(sampling_t *s, ext_store_t *store)
{
    s->ext = store;
}

uint32_t sampling_next_index(const sampling_t *s)
{
    return s->index;
}

static void skip(sampling_t *s, uint32_t n)
{
    s->index += n;
    s->stats.gap_samples += n;
}

/* close the slot being assembled; a slot that never completed is a lost sample */
static void close_slot(sampling_t *s)
{
    if (s->have != 0u && s->have != HAVE_ALL) {
        s->stats.partial++;
        skip(s, 1);
    }
    s->have = 0;
}

static void complete(sampling_t *s)
{
    ring_sample_t r = { .index = s->index };
    rk_sample_from_raw(s->raw, &s->scales, &r.s); /* FW-4: the one place counts become SI */
    if (s->ext != NULL) ext_store_push(s->ext, s->index, s->raw); /* exact counts: no float round trip */
    if (!ringbuf_push(s->ring, &r)) s->stats.ring_full++; /* the pipeline sees the index jump */
    s->stats.samples++;
    s->index++;
}

/* After an overrun the clock placed `index`; a clock (or a FIFO level with missing words) one slot off would shift
 * every later timestamp. The slot counter of the first word left in the FIFO says which slot it really is, modulo
 * 4, so move to the nearest index that agrees with it. Never backwards past what was already used. */
static void resync(sampling_t *s, uint8_t cnt)
{
    s->resync = false;
    if (!s->phase_known) return;
    const uint32_t off = (uint32_t)((cnt - s->phase - s->index) & 3u); /* slots to add, modulo 4 */
    if (off == 3u && s->index > s->resync_floor) {
        s->index--; /* one slot early is nearer than three late; that index was skipped as a gap just now */
        s->stats.gap_samples--;
    } else {
        skip(s, off);
    }
}

static void word(sampling_t *s, const lsm_fifo_word_t *w)
{
    const uint8_t sensor = (uint8_t)(w->tag >> 3);
    const uint8_t cnt = (uint8_t)((w->tag >> 1) & 3u);
    uint8_t bit, base;
    switch (sensor) {
    case LSM_TAG_GYRO: bit = HAVE_GYRO; base = 3; break;
    case LSM_TAG_ACCEL: bit = HAVE_ACCEL; base = 0; break;
    case LSM_TAG_HIGHG: bit = HAVE_HIGHG; base = 6; break;
    default: s->stats.other_words++; return;
    }
    if (!s->started) {
        if (s->resync) resync(s, cnt);
        s->started = true;
        s->slot_cnt = cnt;
        s->have = 0;
        s->phase = (uint8_t)((cnt - s->index) & 3u);
        s->phase_known = true;
    } else if (cnt != s->slot_cnt || (s->have & bit) != 0u) {
        uint32_t delta = (uint32_t)((cnt - s->slot_cnt) & 3u);
        if (delta == 0u) delta = 4u; /* same slot counter but the sensor repeats: four slots on */
        close_slot(s);
        skip(s, delta - 1u); /* whole slots that never reached us */
        s->slot_cnt = cnt;
    }
    for (int i = 0; i < 3; i++) {
        s->raw[base + i] = (int16_t)(uint16_t)((uint16_t)w->d[2 * i] | ((uint16_t)w->d[2 * i + 1] << 8));
    }
    s->have |= bit;
    if (s->have == HAVE_ALL) complete(s);
}

void sampling_restart(sampling_t *s)
{
    close_slot(s);
    s->started = false;
    s->resync = false;
    s->phase_known = false; /* the slot counter starts over: the old phase means nothing */
    s->restart = true;
}

void sampling_feed(sampling_t *s, const lsm_fifo_word_t *w, size_t n, size_t level, bool overrun, uint32_t now_index)
{
    const bool restarted = s->restart && n > 0; /* an empty read places nothing: wait for the first words */
    if (overrun || restarted) {
        /* Overrun: the FIFO overwrote its oldest words: what is left starts somewhere after our last slot, and the
         * slot counter cannot say where. Restart: the same, the FIFO began again after a hole. The FIFO held
         * `level` words, the newest ending at the caller's clock; this read got the oldest n of them, so the first
         * word here is (level + 2) / 3 slots before the clock (a slot cut in half at the FIFO's head counts as one:
         * it is dropped as a partial). pbt-findings.md #1: placing by n instead of level pushed every later index
         * (level - n) / 3 ahead. */
        if (overrun) s->stats.overruns++;
        close_slot(s);
        s->started = false;
        if (level < n) level = n;
        uint32_t batch = (uint32_t)((level + 2u) / 3u);
        uint32_t first = now_index + 1u >= batch ? now_index + 1u - batch : 0u;
        s->resync_floor = s->index;
        if (first > s->index) skip(s, first - s->index);
        s->resync = !restarted; /* after a restart there is no slot-counter phase to compare with */
        if (restarted) s->restart = false;
    }
    for (size_t i = 0; i < n; i++) word(s, &w[i]);
}

void sampling_clock_anchor(sampling_clock_t *c, int64_t us, uint32_t next_index, size_t words_read, size_t words_left)
{
    if (next_index == 0u || words_read == 0u) return;
    c->valid = true;
    c->us = us;
    c->index = next_index - 1u + (uint32_t)(words_left / 3u);
}

uint32_t sampling_clock_now(const sampling_clock_t *c, int64_t us)
{
    if (!c->valid) return 0u;
    if (us <= c->us) return c->index;
    return c->index + (uint32_t)((us - c->us) * RK_SAMPLE_RATE_HZ / 1000000);
}

bool sampling_clock_index_at(const sampling_clock_t *c, int64_t us, uint32_t *index)
{
    if (!c->valid) return false;
    /* signed offset: the mic event is usually a few ms older than the latest anchor */
    const int64_t d = (us - c->us) * RK_SAMPLE_RATE_HZ / 1000000;
    if (d < 0 && (uint64_t)(-d) > c->index) return false;
    *index = (uint32_t)((int64_t)c->index + d);
    return true;
}

bool sampling_clock_uptime_ms_of(const sampling_clock_t *c, uint32_t index, uint32_t *uptime_ms)
{
    if (!c->valid) return false;
    const int64_t d_samples = (int64_t)(int32_t)(index - c->index); /* indices wrap; a shot is near "now" */
    *uptime_ms = (uint32_t)((c->us + d_samples * 1000000 / RK_SAMPLE_RATE_HZ) / 1000);
    return true;
}
