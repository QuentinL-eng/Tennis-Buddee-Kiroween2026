/* See pbt_shim.h. Test-only: heap allocation is fine here (host tests), never in firmware or core. */
#include "pbt_shim.h"

#include <stdlib.h>
#include <string.h>

#include "backlog.h"
#include "link_sm.h"
#include "ringbuf.h"
#include "sample_ring.h"
#include "sampling.h"
#include "storage_fake.h"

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

void pbt_sampler_feed(pbt_sampler *p, const uint8_t *words, size_t n, size_t level, bool overrun,
                      uint32_t now_index)
{
    lsm_fifo_word_t *w = calloc(n ? n : 1u, sizeof *w);
    if (w == NULL) return;
    for (size_t i = 0; i < n; i++) {
        w[i].tag = words[7 * i];
        memcpy(w[i].d, &words[7 * i + 1], 6);
    }
    sampling_feed(&p->s, w, n, level, overrun, now_index);
    free(w);
}

void pbt_sampler_restart(pbt_sampler *p) { sampling_restart(&p->s); }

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

/* ---- racket ---------------------------------------------------------------------------------------------------- */
#define TX_MSG_MAX 512u
#define TX_QUEUE_MAX 64u

struct pbt_racket {
    uint8_t *mem;
    uint32_t mem_bytes;
    fake_flash_t flash;
    backlog_t backlog;
    link_sm_t link;
    uint32_t tx_cap, tx_head, tx_n;
    uint8_t tx_msg[TX_QUEUE_MAX][TX_MSG_MAX];
    size_t tx_len[TX_QUEUE_MAX];
};

static int tx_send(void *ctx, const uint8_t *msg, size_t len)
{
    pbt_racket *r = ctx;
    if (r->tx_n >= r->tx_cap || len > TX_MSG_MAX) return 1; /* BLE queue full: link_sm tries again later */
    const uint32_t at = (r->tx_head + r->tx_n) % TX_QUEUE_MAX;
    memcpy(r->tx_msg[at], msg, len);
    r->tx_len[at] = len;
    r->tx_n++;
    return 0;
}

static void start(pbt_racket *r)
{
    (void)backlog_init(&r->backlog, &r->flash.storage);
    const link_tx_t tx = { tx_send, r };
    link_sm_init(&r->link, &r->backlog, &tx);
    r->tx_head = r->tx_n = 0;
}

pbt_racket *pbt_racket_new(uint32_t flash_slots, uint32_t tx_capacity)
{
    pbt_racket *r = calloc(1, sizeof *r);
    if (r == NULL) return NULL;
    r->mem_bytes = flash_slots * RK_BACKLOG_SLOT_BYTES;
    r->mem = malloc(r->mem_bytes);
    r->tx_cap = tx_capacity < 1u ? 1u : (tx_capacity > TX_QUEUE_MAX ? TX_QUEUE_MAX : tx_capacity);
    if (r->mem == NULL ||
        !fake_flash_init(&r->flash, r->mem, r->mem_bytes, RK_FLASH_SECTOR_BYTES, RK_FLASH_PAGE_BYTES)) {
        pbt_racket_free(r);
        return NULL;
    }
    start(r);
    return r;
}

void pbt_racket_free(pbt_racket *r)
{
    if (r == NULL) return;
    free(r->mem);
    free(r);
}

int pbt_racket_hit(pbt_racket *r, uint32_t shot_id, uint32_t seed)
{
    static int16_t counts[RK_WINDOW_SAMPLES][9];
    static uint8_t payload[BACKLOG_MAX_PAYLOAD];
    for (uint32_t k = 0; k < RK_WINDOW_SAMPLES; k++) {
        for (uint32_t c = 0; c < 9; c++) counts[k][c] = (int16_t)(uint16_t)((seed * 2654435761u) ^ (k * 9u + c) * 40503u);
    }
    tb_shot_summary_t sum;
    memset(&sum, 0, sizeof sum);
    sum.shot_id = shot_id;
    sum.window_samples = RK_WINDOW_SAMPLES;
    sum.impact_index = RK_WINDOW_PRE_SAMPLES;
    sum.window_chunks = LINK_CHUNKS;
    sum.analysis.tag = TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE;
    const rk_scales_t sc = { 0.0047858f, 0.0012217f, 0.1021555f };
    const int n = link_pack_shot(&sum, (const int16_t(*)[9])counts, &sc, payload, sizeof payload);
    if (n < 0) return BACKLOG_ERR_ARG;
    return backlog_put(&r->backlog, shot_id, payload, (uint32_t)n);
}

void pbt_racket_connect(pbt_racket *r, bool up, uint32_t now_ms)
{
    if (!up) r->tx_head = r->tx_n = 0;
    link_sm_connected(&r->link, up, now_ms);
}

void pbt_racket_step(pbt_racket *r, uint32_t now_ms)
{
    link_sm_poll(&r->link, now_ms);
    (void)backlog_service(&r->backlog, !r->link.in_flight, r->link.connected);
}

int pbt_racket_ack(pbt_racket *r, uint32_t shot_id) { return (int)link_sm_on_ack(&r->link, shot_id); }

int pbt_racket_request(pbt_racket *r, uint32_t shot_id, const uint8_t *chunks, size_t n)
{
    return (int)link_sm_on_request_chunks(&r->link, shot_id, chunks, n);
}

size_t pbt_racket_take_tx(pbt_racket *r, uint8_t *buf, size_t cap)
{
    if (r->tx_n == 0) return 0;
    const size_t len = r->tx_len[r->tx_head];
    if (len > cap) return 0;
    memcpy(buf, r->tx_msg[r->tx_head], len);
    r->tx_head = (r->tx_head + 1u) % TX_QUEUE_MAX;
    r->tx_n--;
    return len;
}

void pbt_racket_planned_reboot(pbt_racket *r)
{
    /* as link_task.c's Reboot handler: spill what is in RAM (no link, not idle) before restarting */
    for (int i = 0; i < 2000 && backlog_stats(&r->backlog).ram > 0; i++) (void)backlog_service(&r->backlog, false, false);
    fake_flash_power_on(&r->flash);
    start(r);
}

void pbt_racket_power_cut(pbt_racket *r, uint32_t bytes, uint32_t now_ms)
{
    fake_flash_cut_power_after(&r->flash, bytes);
    for (int i = 0; i < 400 && r->flash.powered; i++) pbt_racket_step(r, now_ms);
    fake_flash_power_on(&r->flash);
    start(r);
}

size_t pbt_racket_ram_ids(const pbt_racket *r, uint32_t *out, size_t max)
{
    size_t n = 0;
    for (uint32_t i = 0; i < RK_BACKLOG_RAM_SLOTS && n < max; i++) {
        if (r->backlog.ram[i].used) out[n++] = r->backlog.ram[i].e.shot_id;
    }
    return n;
}

size_t pbt_racket_flash_ids(const pbt_racket *r, uint32_t *out, size_t max)
{
    size_t n = 0;
    for (uint32_t i = 0; i < r->backlog.nslots && n < max; i++) {
        if (r->backlog.slots[i].state == SLOT_PENDING) out[n++] = r->backlog.slots[i].e.shot_id;
    }
    return n;
}

void pbt_racket_stats(const pbt_racket *r, uint32_t out[7])
{
    const backlog_stats_t s = backlog_stats(&r->backlog);
    out[0] = s.ram;
    out[1] = s.flash;
    out[2] = s.flash_free;
    out[3] = s.flash_slots;
    out[4] = s.dropped;
    out[5] = s.crc_errors;
    out[6] = s.torn;
}

uint32_t pbt_racket_flash_bytes(const pbt_racket *r) { return r->mem_bytes; }

void pbt_racket_flip_bit(pbt_racket *r, uint32_t byte_offset, uint32_t bit)
{
    if (byte_offset < r->mem_bytes) r->mem[byte_offset] ^= (uint8_t)(1u << (bit & 7u));
}

/* ---- flash alone ----------------------------------------------------------------------------------------------- */
struct pbt_flash {
    fake_flash_t f;
    uint8_t *mem;
};

pbt_flash *pbt_flash_new(uint32_t sectors)
{
    pbt_flash *p = calloc(1, sizeof *p);
    if (p == NULL) return NULL;
    p->mem = malloc((size_t)sectors * RK_FLASH_SECTOR_BYTES);
    if (p->mem == NULL || !fake_flash_init(&p->f, p->mem, sectors * RK_FLASH_SECTOR_BYTES, RK_FLASH_SECTOR_BYTES,
                                           RK_FLASH_PAGE_BYTES)) {
        pbt_flash_free(p);
        return NULL;
    }
    return p;
}

void pbt_flash_free(pbt_flash *p)
{
    if (p == NULL) return;
    free(p->mem);
    free(p);
}

int pbt_flash_write(pbt_flash *p, uint32_t off, const uint8_t *data, size_t n)
{
    return storage_write(&p->f.storage, off, data, n);
}

int pbt_flash_erase(pbt_flash *p, uint32_t sector)
{
    return storage_erase_sector(&p->f.storage, sector * RK_FLASH_SECTOR_BYTES);
}

void pbt_flash_read(pbt_flash *p, uint32_t off, uint8_t *out, size_t n) { (void)storage_read(&p->f.storage, off, out, n); }
