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
    if (!ringbuf_push(s->ring, &r)) s->stats.ring_full++; /* the pipeline sees the index jump */
    s->stats.samples++;
    s->index++;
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
        s->started = true;
        s->slot_cnt = cnt;
        s->have = 0;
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

void sampling_feed(sampling_t *s, const lsm_fifo_word_t *w, size_t n, bool overrun, uint32_t now_index)
{
    if (overrun) {
        /* the FIFO overwrote its oldest words: what is left starts somewhere after our last slot, and the slot
         * counter cannot say where. The caller's clock places the n words (about n / 3 samples) ending now. */
        s->stats.overruns++;
        close_slot(s);
        s->started = false;
        uint32_t batch = (uint32_t)(n / 3u);
        uint32_t first = now_index + 1u >= batch ? now_index + 1u - batch : 0u;
        if (first > s->index) skip(s, first - s->index);
    }
    for (size_t i = 0; i < n; i++) word(s, &w[i]);
}
