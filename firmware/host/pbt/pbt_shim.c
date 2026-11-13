/* See pbt_shim.h. Test-only: heap allocation is fine here (host tests), never in firmware or core. */
#include "pbt_shim.h"

#include <stdlib.h>
#include <string.h>

#include "ringbuf.h"
#include "sample_ring.h"
#include "sampling.h"

struct pbt_ring {
    ringbuf_t rb;
    uint32_t *store;
};

pbt_ring *pbt_ring_new(uint32_t capacity)
{
    pbt_ring *r = calloc(1, sizeof *r);
    if (r == NULL) return NULL;
    r->store = calloc(capacity ? capacity : 1u, sizeof *r->store);
    if (r->store == NULL || !ringbuf_init(&r->rb, r->store, sizeof *r->store, capacity)) {
        pbt_ring_free(r);
        return NULL;
    }
    return r;
}

void pbt_ring_free(pbt_ring *r)
{
    if (r == NULL) return;
    free(r->store);
    free(r);
}

bool pbt_ring_push(pbt_ring *r, uint32_t v) { return ringbuf_push(&r->rb, &v); }
bool pbt_ring_pop(pbt_ring *r, uint32_t *out) { return ringbuf_pop(&r->rb, out); }
uint32_t pbt_ring_count(pbt_ring *r) { return ringbuf_count(&r->rb); }
uint32_t pbt_ring_dropped(pbt_ring *r) { return ringbuf_dropped(&r->rb); }

struct pbt_sampler {
    sampling_t s;
    ringbuf_t rb;
    ring_sample_t *store;
};

pbt_sampler *pbt_sampler_new(uint32_t ring_capacity)
{
    pbt_sampler *p = calloc(1, sizeof *p);
    if (p == NULL) return NULL;
    p->store = calloc(ring_capacity, sizeof *p->store);
    if (p->store == NULL || !ringbuf_init(&p->rb, p->store, sizeof *p->store, ring_capacity)) {
        pbt_sampler_free(p);
        return NULL;
    }
    const rk_scales_t unit = { 1.0f, 1.0f, 1.0f };
    sampling_init(&p->s, &p->rb, &unit);
    return p;
}

void pbt_sampler_free(pbt_sampler *p)
{
    if (p == NULL) return;
    free(p->store);
    free(p);
}

void pbt_sampler_feed(pbt_sampler *p, const uint8_t *words, size_t n, bool overrun, uint32_t now_index)
{
    lsm_fifo_word_t *w = calloc(n ? n : 1u, sizeof *w);
    if (w == NULL) return;
    for (size_t i = 0; i < n; i++) {
        w[i].tag = words[7 * i];
        memcpy(w[i].d, &words[7 * i + 1], 6);
    }
    sampling_feed(&p->s, w, n, overrun, now_index);
    free(w);
}

size_t pbt_sampler_drain(pbt_sampler *p, uint32_t *index, int32_t *ax, int32_t *gx, int32_t *hx, size_t max)
{
    size_t k = 0;
    ring_sample_t r;
    while (k < max && ringbuf_pop(&p->rb, &r)) {
        index[k] = r.index;
        ax[k] = (int32_t)r.s.ax;
        gx[k] = (int32_t)r.s.gx;
        hx[k] = (int32_t)r.s.hx;
        k++;
    }
    return k;
}

void pbt_sampler_stats(const pbt_sampler *p, uint32_t out[7])
{
    const sampling_stats_t *st = &p->s.stats;
    out[0] = st->samples;
    out[1] = st->gap_samples;
    out[2] = st->partial;
    out[3] = st->overruns;
    out[4] = st->ring_full;
    out[5] = st->other_words;
    out[6] = sampling_next_index(&p->s);
}
