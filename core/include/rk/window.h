/* Sample history, impact windows and window packing (requirements C-9, C-10, C-11).
 * A window is RK_WINDOW_SAMPLES samples, sensor frame, SI: indices [impact - PRE, impact + POST), so the impact
 * sample sits at position RK_WINDOW_PRE_SAMPLES. Missing indices (gaps) are zero-filled and counted. */
#ifndef RK_WINDOW_H
#define RK_WINDOW_H

#include <stdbool.h>
#include <stdint.h>

#include "rk/config.h"
#include "rk/status.h"
#include "rk/units.h"

_Static_assert(RK_HISTORY_SAMPLES >= RK_WINDOW_SAMPLES, "history must hold a whole window");

typedef struct {
    rk_sample_t s[RK_HISTORY_SAMPLES];
    uint32_t index[RK_HISTORY_SAMPLES]; /* which sample index each slot holds */
    bool valid[RK_HISTORY_SAMPLES];
    bool have_latest;
    uint32_t latest;
} rk_history_t;

enum {
    RK_SAT_ACCEL = 1u << 0,
    RK_SAT_GYRO = 1u << 1,
    RK_SAT_HIGHG = 1u << 2
};

typedef struct {
    rk_sample_t s[RK_WINDOW_SAMPLES];
    uint32_t first_index;
    uint16_t missing;   /* zero-filled samples (gaps) */
    uint8_t saturation; /* RK_SAT_* bits, any sample within RK_SATURATION_FRACTION of the clip point */
} rk_window_t;

void rk_history_init(rk_history_t *h);
void rk_history_push(rk_history_t *h, uint32_t index, const rk_sample_t *s);

/* RK_ERR_NOT_READY until sample impact + POST - 1 has been pushed; RK_ERR_TOO_OLD if the window start has
 * already been overwritten. `scales` gives the clip points for the saturation flags. */
rk_status_t rk_window_extract(const rk_history_t *h, uint32_t impact_index, const rk_scales_t *scales,
                              rk_window_t *out);

/* Pack to int16 counts with the sensor scales (round half away from zero). A window built from raw counts packs
 * back to exactly those counts. Returns how many values had to be clamped to the int16 range. */
uint32_t rk_window_pack(const rk_window_t *w, const rk_scales_t *scales, int16_t out[RK_WINDOW_SAMPLES][9]);

#endif /* RK_WINDOW_H */
