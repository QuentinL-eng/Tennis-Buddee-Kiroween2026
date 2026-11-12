#include "rk/frame.h"

#include <math.h>
#include <stddef.h>

#include "rk/config.h"

rk_status_t rk_frame_init(rk_frame_t *out, const float m[9])
{
    if (out == NULL || m == NULL) {
        return RK_ERR_ARG;
    }
    for (int i = 0; i < 3; i++) {
        for (int j = 0; j < 3; j++) {
            float dot = m[3 * i] * m[3 * j] + m[3 * i + 1] * m[3 * j + 1] + m[3 * i + 2] * m[3 * j + 2];
            float want = (i == j) ? 1.0f : 0.0f;
            if (!(fabsf(dot - want) <= RK_ROTATION_TOLERANCE)) { /* also catches NaN */
                return RK_ERR_NOT_ROTATION;
            }
        }
    }
    float det = m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) +
                m[2] * (m[3] * m[7] - m[4] * m[6]);
    if (!(fabsf(det - 1.0f) <= RK_ROTATION_TOLERANCE)) {
        return RK_ERR_NOT_ROTATION;
    }
    for (int k = 0; k < 9; k++) {
        out->m[k] = m[k];
    }
    return RK_OK;
}

void rk_frame_apply(const rk_frame_t *r, const float in[3], float out[3])
{
    const float x = in[0], y = in[1], z = in[2];
    out[0] = r->m[0] * x + r->m[1] * y + r->m[2] * z;
    out[1] = r->m[3] * x + r->m[4] * y + r->m[5] * z;
    out[2] = r->m[6] * x + r->m[7] * y + r->m[8] * z;
}

void rk_frame_sample(const rk_frame_t *r, const rk_sample_t *in, rk_sample_t *out)
{
    float a[3] = { in->ax, in->ay, in->az };
    float g[3] = { in->gx, in->gy, in->gz };
    float h[3] = { in->hx, in->hy, in->hz };
    rk_frame_apply(r, a, a);
    rk_frame_apply(r, g, g);
    rk_frame_apply(r, h, h);
    out->ax = a[0]; out->ay = a[1]; out->az = a[2];
    out->gx = g[0]; out->gy = g[1]; out->gz = g[2];
    out->hx = h[0]; out->hy = h[1]; out->hz = h[2];
}
