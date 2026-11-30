/* Raw extension delivery (capture spec CAP-37, CAP-38, CAP-41): turns the middle-out blocks of extension.h into
 * RawBlock notifications, and only when the shot delivery has nothing left to send (link_sm_drained). No BLE calls, so
 * it runs on the host. Blocks are best effort: not acked, never resent; a refused block stays pending and is offered
 * again, so a full link only pauses the extension.
 *
 * Only raw_debug mode runs it; in production mode nothing is built and nothing is sent. */
#ifndef LINK_EXT_H
#define LINK_EXT_H

#include <stdbool.h>
#include <stdint.h>

#include "extension.h"
#include "link_sm.h"
#include "rk/units.h"

typedef struct {
    ext_sched_t sched;
    rk_scales_t scales; /* the scales of the counts in the store; every block states them (principle 3) */
    uint32_t seq;       /* RawBlock.seq */
} link_ext_t;

void link_ext_init(link_ext_t *x, const rk_scales_t *scales);

/* A new impact was detected: end the running extension (what it did not send is counted as abandoned). */
void link_ext_on_impact(link_ext_t *x, const ext_store_t *store);

/* The shot's summary and window are stored for delivery: begin around `impact_index`. Call only in raw_debug mode. */
void link_ext_on_window(link_ext_t *x, const ext_store_t *store, uint32_t impact_index);

/* Send up to `max_blocks` blocks if `l` is drained. Returns the number queued. `raw_mode` false returns 0. */
uint32_t link_ext_pump(link_ext_t *x, const ext_store_t *store, const link_sm_t *l, const link_tx_t *tx,
                       bool raw_mode, uint32_t max_blocks);

#endif /* LINK_EXT_H */
