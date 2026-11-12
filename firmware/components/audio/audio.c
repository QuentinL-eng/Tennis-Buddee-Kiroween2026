/* Mic trigger logic. See audio.h. */
#include "audio.h"

#include <string.h>

#include "rk/config.h"

#define FLOOR_SHIFT 4 /* floor follows non-trigger frame peaks with weight 1/16 (~80 ms at 5 ms frames) */

static uint32_t mag(int32_t x)
{
    return x < 0 ? (uint32_t)(-(int64_t)x) : (uint32_t)x;
}

void mic_trig_init(mic_trig_t *t)
{
    memset(t, 0, sizeof *t);
}

void mic_dc_remove(mic_dc_t *d, int32_t *x, size_t n)
{
    for (size_t i = 0; i < n; i++) {
        const int64_t v = (int64_t)x[i] * 1024;
        if (!d->started) {
            d->dc_q10 = v;
            d->started = true;
        }
        d->dc_q10 += (v - d->dc_q10) / 1024;
        int64_t y = (v - d->dc_q10) / 1024;
        if (y > INT32_MAX) y = INT32_MAX;
        if (y < INT32_MIN) y = INT32_MIN;
        x[i] = (int32_t)y;
    }
}

bool mic_trig_frame(mic_trig_t *t, const int32_t *x, size_t n, int64_t t0_us, int64_t *at_us)
{
    if (n == 0) return false;
    t->frames++;
    uint32_t peak = 0;
    for (size_t i = 0; i < n; i++) {
        const uint32_t m = mag(x[i]);
        if (m > peak) peak = m;
    }
    if (!t->have_floor) { /* the first frame only teaches the floor */
        t->floor = peak;
        t->have_floor = true;
        return false;
    }
    /* floor <= 2^23 (24-bit samples), so floor x ratio fits in 32 bits */
    const uint32_t floor_level = t->floor * (uint32_t)RK_MIC_TRIGGER_FLOOR_RATIO;
    const uint32_t level = floor_level > (uint32_t)RK_MIC_TRIGGER_COUNTS ? floor_level : (uint32_t)RK_MIC_TRIGGER_COUNTS;
    if (peak < level) {
        if (peak < (uint32_t)RK_MIC_TRIGGER_COUNTS) { /* loud frames never raise the floor */
            t->floor = (uint32_t)((int64_t)t->floor + (((int64_t)peak - (int64_t)t->floor) / (1 << FLOOR_SHIFT)));
        }
        return false;
    }
    size_t onset = 0;
    while (onset < n && mag(x[onset]) < level) onset++;
    const int64_t at = t0_us + (int64_t)onset * 1000000 / RK_MIC_RATE_HZ;
    if (t->have_last && at - t->last_us < (int64_t)RK_MIC_REFRACTORY_MS * 1000) return false;
    t->have_last = true;
    t->last_us = at;
    t->triggers++;
    *at_us = at;
    return true;
}
