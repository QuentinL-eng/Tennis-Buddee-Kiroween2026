/* Raw extension delivery. See link_ext.h. */
#include "link_ext.h"

#include <string.h>

_Static_assert(EXT_BLOCK_SAMPLES == sizeof(((tb_raw_block_t *)0)->samples) / sizeof(tb_sample9_t),
               "a block is exactly what one RawBlock carries");

void link_ext_init(link_ext_t *x, const rk_scales_t *scales)
{
    memset(x, 0, sizeof *x);
    x->scales = *scales;
    ext_sched_init(&x->sched);
}

void link_ext_on_impact(link_ext_t *x, const ext_store_t *store)
{
    ext_sched_stop(&x->sched, store);
}

void link_ext_on_window(link_ext_t *x, const ext_store_t *store, uint32_t impact_index)
{
    ext_sched_start(&x->sched, store, impact_index);
}

static bool encode(const link_ext_t *x, const ext_block_t *b, uint8_t *buf, size_t cap, size_t *len)
{
    tb_raw_block_t m;
    memset(&m, 0, sizeof m);
    m.seq = x->seq;
    m.first_sample = b->first_sample;
    m.gaps_total = x->sched.abandoned; /* samples wanted but never sent, since boot */
    m.accel_scale = x->scales.accel_mps2_per_count;
    m.gyro_scale = x->scales.gyro_rads_per_count;
    m.highg_scale = x->scales.highg_mps2_per_count;
    m.samples_count = b->n;
    for (uint8_t k = 0; k < b->n; k++) {
        const int16_t *v = b->counts[k];
        m.samples[k] = (tb_sample9_t){ v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8] };
    }
    return tb_raw_block_encode(&m, buf, cap, len) == TB_OK;
}

uint32_t link_ext_pump(link_ext_t *x, const ext_store_t *store, const link_sm_t *l, const link_tx_t *tx,
                       bool raw_mode, uint32_t max_blocks)
{
    if (!raw_mode || !link_sm_drained(l)) return 0;
    uint32_t sent = 0;
    while (sent < max_blocks) {
        ext_block_t b;
        if (!ext_sched_peek(&x->sched, store, &b)) break;
        uint8_t buf[TB_RAW_BLOCK_MAX_SIZE];
        size_t len = 0;
        if (!encode(x, &b, buf, sizeof buf, &len)) break; /* cannot happen: the sizes are asserted */
        if (tx->send(tx->ctx, buf, len) != 0) break;       /* link full: the block stays pending, try again later */
        ext_sched_commit(&x->sched);
        x->seq++;
        sent++;
    }
    return sent;
}
