#include "rk/window.h"

#include <math.h>
#include <stddef.h>
#include <string.h>

static bool at_or_after(uint32_t a, uint32_t b)
{
    return (int32_t)(a - b) >= 0;
}

void rk_history_init(rk_history_t *h)
{
    memset(h, 0, sizeof *h);
}

void rk_history_push(rk_history_t *h, uint32_t index, const rk_sample_t *s)
{
    const uint32_t slot = index % RK_HISTORY_SAMPLES;
    h->s[slot] = *s;
    h->index[slot] = index;
    h->valid[slot] = true;
    if (!h->have_latest || at_or_after(index, h->latest)) {
        h->latest = index;
        h->have_latest = true;
    }
}

static uint8_t saturation_of(const rk_sample_t *s, const rk_scales_t *sc)
{
    const float a = RK_SATURATION_FRACTION * 32767.0f * sc->accel_mps2_per_count;
    const float g = RK_SATURATION_FRACTION * 32767.0f * sc->gyro_rads_per_count;
    const float h = RK_SATURATION_FRACTION * 32767.0f * sc->highg_mps2_per_count;
    uint8_t f = 0;
    if (fabsf(s->ax) >= a || fabsf(s->ay) >= a || fabsf(s->az) >= a) f |= RK_SAT_ACCEL;
    if (fabsf(s->gx) >= g || fabsf(s->gy) >= g || fabsf(s->gz) >= g) f |= RK_SAT_GYRO;
    if (fabsf(s->hx) >= h || fabsf(s->hy) >= h || fabsf(s->hz) >= h) f |= RK_SAT_HIGHG;
    return f;
}

rk_status_t rk_window_extract(const rk_history_t *h, uint32_t impact_index, const rk_scales_t *scales,
                              rk_window_t *out)
{
    if (h == NULL || scales == NULL || out == NULL) {
        return RK_ERR_ARG;
    }
    const uint32_t first = impact_index - RK_WINDOW_PRE_SAMPLES;
    const uint32_t last = first + RK_WINDOW_SAMPLES - 1u;
    if (!h->have_latest || !at_or_after(h->latest, last)) {
        return RK_ERR_NOT_READY;
    }
    if (!at_or_after(first, h->latest - (RK_HISTORY_SAMPLES - 1u))) {
        return RK_ERR_TOO_OLD;
    }
    out->first_index = first;
    out->missing = 0;
    out->saturation = 0;
    for (uint32_t k = 0; k < RK_WINDOW_SAMPLES; k++) {
        const uint32_t idx = first + k;
        const uint32_t slot = idx % RK_HISTORY_SAMPLES;
        if (h->valid[slot] && h->index[slot] == idx) {
            out->s[k] = h->s[slot];
            out->saturation |= saturation_of(&out->s[k], scales);
        } else {
            memset(&out->s[k], 0, sizeof out->s[k]);
            out->missing++;
        }
    }
    return RK_OK;
}

static int16_t pack_one(float v, float scale, uint32_t *clamped)
{
    float q = v / scale;
    if (q != q) { /* NaN: treat as missing data */
        (*clamped)++;
        return 0;
    }
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q >= 32768.0f) { (*clamped)++; return 32767; }
    if (q <= -32769.0f) { (*clamped)++; return -32768; }
    return (int16_t)q;
}

uint32_t rk_window_pack(const rk_window_t *w, const rk_scales_t *sc, int16_t out[RK_WINDOW_SAMPLES][9])
{
    uint32_t clamped = 0;
    for (uint32_t k = 0; k < RK_WINDOW_SAMPLES; k++) {
        const rk_sample_t *s = &w->s[k];
        const float v[9] = { s->ax, s->ay, s->az, s->gx, s->gy, s->gz, s->hx, s->hy, s->hz };
        const float scale[3] = { sc->accel_mps2_per_count, sc->gyro_rads_per_count, sc->highg_mps2_per_count };
        for (int c = 0; c < 9; c++) {
            out[k][c] = pack_one(v[c], scale[c / 3], &clamped);
        }
    }
    return clamped;
}
