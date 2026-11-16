#include "rk/impact.h"

#include <math.h>
#include <stddef.h>

#include "rk/config.h"

/* a is at or after b in the running sample counter (wrap-safe) */
static bool at_or_after(uint32_t a, uint32_t b)
{
    return (int32_t)(a - b) >= 0;
}

void rk_impact_init(rk_impact_det_t *d)
{
    d->have_prev = false;
    d->prev_index = 0;
    d->prev_h[0] = d->prev_h[1] = d->prev_h[2] = 0.0f;
    d->prev_gyro_rads = 0.0f;
    d->in_refractory = false;
    d->refractory_until = 0;
    d->have_small_jump = false;
    d->small_jump_index = 0;
    d->small_jump = 0.0f;
    d->small_jump_moving = false;
    d->have_moving = false;
    d->last_moving_index = 0;
    d->mic_pending = false;
    d->mic_until = 0;
}

/* The mic swing gate: some sample before `index`, within the lookback, turned faster than the gate. */
static bool moved_before(const rk_impact_det_t *d, uint32_t index)
{
    return d->have_moving && at_or_after(d->last_moving_index + RK_MIC_SWING_LOOKBACK_SAMPLES, index);
}

static bool refractory(const rk_impact_det_t *d, uint32_t index)
{
    return d->in_refractory && !at_or_after(index, d->refractory_until);
}

static void emit(rk_impact_det_t *d, uint32_t index, rk_detector_t det, float jump, rk_impact_t *out)
{
    out->sample_index = index;
    out->detector = det;
    out->jump_mps2 = jump;
    d->in_refractory = true;
    d->refractory_until = index + RK_IMPACT_REFRACTORY_SAMPLES;
    d->mic_pending = false;
    d->have_small_jump = false;
}

bool rk_impact_feed(rk_impact_det_t *d, uint32_t index, const rk_sample_t *s, rk_impact_t *out)
{
    const float h[3] = { s->hx, s->hy, s->hz };
    const float gyro = sqrtf(s->gx * s->gx + s->gy * s->gy + s->gz * s->gz);
    bool fired = false;

    if (d->mic_pending && !at_or_after(d->mic_until, index)) {
        d->mic_pending = false; /* no confirming jump arrived in time */
    }
    if (d->have_prev && index == d->prev_index + 1u && !refractory(d, index)) {
        const float dx = h[0] - d->prev_h[0], dy = h[1] - d->prev_h[1], dz = h[2] - d->prev_h[2];
        const float jump = sqrtf(dx * dx + dy * dy + dz * dz);
        if (jump > RK_IMPACT_JUMP_MPS2 && d->prev_gyro_rads > RK_IMPACT_GYRO_GATE_RADS) {
            emit(d, index, RK_DETECTOR_HIGHG_JUMP, jump, out);
            fired = true;
        } else if (jump > RK_MIC_CONFIRM_JUMP_MPS2) {
            const bool moving = moved_before(d, index);
            if (d->mic_pending && moving) {
                emit(d, index, RK_DETECTOR_MIC_CONFIRMED, jump, out);
                fired = true;
            } else if (!d->have_small_jump ||
                       !at_or_after(d->small_jump_index + RK_MIC_CONFIRM_SAMPLES, index)) {
                /* remember the FIRST step of a burst (the contact onset) for a late mic trigger; later steps
                 * in the same burst are ring-down and must not move the reported impact sample */
                d->have_small_jump = true;
                d->small_jump_index = index;
                d->small_jump = jump;
                d->small_jump_moving = moving;
            }
        }
    }
    if (gyro > RK_MIC_SWING_GATE_RADS) {
        d->have_moving = true;
        d->last_moving_index = index; /* after the checks: the gate looks only at samples before the jump */
    }
    d->have_prev = true;
    d->prev_index = index;
    d->prev_h[0] = h[0]; d->prev_h[1] = h[1]; d->prev_h[2] = h[2];
    d->prev_gyro_rads = gyro;
    return fired;
}

bool rk_impact_mic(rk_impact_det_t *d, uint32_t index, rk_impact_t *out)
{
    if (refractory(d, index)) {
        return false; /* the hit was already reported (usually by the high-g detector) */
    }
    if (d->have_small_jump && d->small_jump_moving &&
        at_or_after(d->small_jump_index + RK_MIC_CONFIRM_SAMPLES, index) &&
        at_or_after(index + RK_MIC_CONFIRM_SAMPLES, d->small_jump_index)) {
        uint32_t at = d->small_jump_index;
        float jump = d->small_jump;
        emit(d, at, RK_DETECTOR_MIC_CONFIRMED, jump, out);
        return true;
    }
    d->mic_pending = true;
    d->mic_until = index + RK_MIC_CONFIRM_SAMPLES;
    return false;
}
