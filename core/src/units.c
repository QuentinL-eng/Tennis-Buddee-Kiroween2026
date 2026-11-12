#include "rk/units.h"

#include <stddef.h>

#include "rk/config.h"

static const float accel_mg[] = RK_ACCEL_SENS_MG_BY_CODE;
static const float highg_mg[] = RK_HIGHG_SENS_MG_BY_CODE;
static const float gyro_mdps[] = RK_GYRO_SENS_MDPS_BY_CODE;

#define COUNT(a) (sizeof(a) / sizeof((a)[0]))

static int lookup(const float *table, size_t n, uint8_t code, float *out)
{
    if (code >= n || table[code] <= 0.0f) {
        return 0;
    }
    *out = table[code];
    return 1;
}

rk_status_t rk_scales_from_codes(uint8_t fs_xl, uint8_t fs_g, uint8_t fs_hg, rk_scales_t *out)
{
    float a, g, h;
    if (out == NULL) {
        return RK_ERR_ARG;
    }
    if (!lookup(accel_mg, COUNT(accel_mg), fs_xl, &a) || !lookup(gyro_mdps, COUNT(gyro_mdps), fs_g, &g) ||
        !lookup(highg_mg, COUNT(highg_mg), fs_hg, &h)) {
        return RK_ERR_RANGE_CODE;
    }
    /* Same expression shape as RK_*_SCALE_* in config.h, so the pinned codes give bit-identical scales. */
    out->accel_mps2_per_count = a * 0.001f * RK_STANDARD_GRAVITY;
    out->gyro_rads_per_count = g * 0.001f * RK_DEG_TO_RAD;
    out->highg_mps2_per_count = h * 0.001f * RK_STANDARD_GRAVITY;
    return RK_OK;
}

void rk_sample_from_raw(const int16_t raw[9], const rk_scales_t *s, rk_sample_t *out)
{
    out->ax = (float)raw[0] * s->accel_mps2_per_count;
    out->ay = (float)raw[1] * s->accel_mps2_per_count;
    out->az = (float)raw[2] * s->accel_mps2_per_count;
    out->gx = (float)raw[3] * s->gyro_rads_per_count;
    out->gy = (float)raw[4] * s->gyro_rads_per_count;
    out->gz = (float)raw[5] * s->gyro_rads_per_count;
    out->hx = (float)raw[6] * s->highg_mps2_per_count;
    out->hy = (float)raw[7] * s->highg_mps2_per_count;
    out->hz = (float)raw[8] * s->highg_mps2_per_count;
}
