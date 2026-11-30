/* Handle tap gestures. See rk/tap.h. Behaviour follows the old firmware's tapStep and single-jolt detector. */
#include "rk/tap.h"

#include <math.h>
#include <string.h>

#include "rk/config.h"

/* samples per millisecond: the thresholds are in ms, the stream is RK_SAMPLE_RATE_HZ */
#define SAMPLES(ms) ((uint32_t)((ms) * RK_SAMPLE_RATE_HZ / 1000))

_Static_assert(RK_SAMPLE_RATE_HZ % 1000 == 0, "tap times are whole samples");

void rk_tap_init(rk_tap_t *t)
{
    memset(t, 0, sizeof *t);
}

void rk_tap_note_hit(rk_tap_t *t, uint32_t index)
{
    t->have_hit = true;
    t->last_hit = index;
}

static bool within(bool have, uint32_t since, uint32_t now, uint32_t span)
{
    return have && (uint32_t)(now - since) < span;
}

/* Stage 1: one sample of the jolt detector. True when a jolt just completed; *peak = its size in mg. */
static bool jolt_step(rk_tap_t *t, uint32_t index, const float a_mg[3], float *peak)
{
    if (!t->have_base) {
        for (int i = 0; i < 3; i++) t->base_mg[i] = a_mg[i]; /* start at rest */
        t->have_base = true;
    }
    float d[3];
    for (int i = 0; i < 3; i++) d[i] = a_mg[i] - t->base_mg[i];
    const float dev = sqrtf(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
    if (dev > t->bump_mg) {
        t->bump_mg = dev;
        for (int i = 0; i < 3; i++) t->bump_d_mg[i] = d[i];
    }

    if (t->open) {
        t->lag++;
        if (dev > t->peak_mg) {
            t->peak_mg = dev;
            for (int i = 0; i < 3; i++) t->peak_d_mg[i] = d[i];
        }
        const bool quiet = dev < (float)RK_TAP_QUIET_MG;
        if (!quiet && t->lag < RK_TAP_MAX_LEN_SAMPLES) return false;
        t->open = false;
        t->lag = 0;
        t->have_end = true;
        t->last_end = index;
        *peak = t->peak_mg;
        t->shadow_mg = RK_TAP_SHADOW_RATIO * t->peak_mg;
        t->jolts++;
        for (int i = 0; i < 3; i++) t->jolt_d_mg[i] = t->peak_d_mg[i];
        return true;
    }
    /* the baseline follows posture, not a ~10 ms tap, and is frozen while a tap is open */
    for (int i = 0; i < 3; i++) t->base_mg[i] += (a_mg[i] - t->base_mg[i]) / (float)(1 << RK_TAP_BASELINE_SHIFT);
    /* After a jolt the racket keeps shaking for a few hundred ms at up to ~45% of it, so the next jolt must beat
     * RK_TAP_SHADOW_RATIO of the last one until the gesture gap has passed (racket 2026-11-22: shakes of
     * 190-390 mg after taps of 430-2500 mg). A light tap alone only needs RK_TAP_TRIGGER_MG. */
    float trigger = (float)RK_TAP_TRIGGER_MG;
    if (within(t->have_end, t->last_end, index, SAMPLES(RK_TAP_GAP_MS)) && t->shadow_mg > trigger) {
        trigger = t->shadow_mg;
    }
    if (dev > trigger && !t->settling &&
        !within(t->have_end, t->last_end, index, SAMPLES(RK_TAP_REFRACTORY_MS) + 1)) {
        t->open = true;
        t->lag = 1;
        t->peak_mg = dev;
        for (int i = 0; i < 3; i++) t->peak_d_mg[i] = d[i];
    }
    return false;
}

/* The side one jolt hit: face if the face-normal (z) part of its peak beats the across-face (y) part by
 * RK_TAP_SIDE_RATIO, edge the other way round, else unknown. */
static uint8_t jolt_side(const float d_mg[3])
{
    const float across = fabsf(d_mg[1]), normal = fabsf(d_mg[2]);
    if (normal >= RK_TAP_SIDE_RATIO * across) return RK_TAP_SIDE_FACE;
    if (across >= RK_TAP_SIDE_RATIO * normal) return RK_TAP_SIDE_EDGE;
    return RK_TAP_SIDE_UNKNOWN;
}

bool rk_tap_feed(rk_tap_t *t, uint32_t index, const float accel_mps2[3], float gyro_max_rads, rk_tap_event_t *ev)
{
    /* A gap closes a jolt that was open (its end was never seen). The racket moved while samples were missing, so
     * the baseline is not trusted again until it has had one time constant of real samples: no jolt may open
     * before then. A gap longer than that time constant starts the baseline over. Lossy legacy streams
     * (room_labeled_22, the robot runs: samples lost in runs of 8-120) gave false taps without this; the racket's
     * own stream has no gaps, so it changes nothing there. Gesture counts carry on. */
    const uint32_t settle = 1u << RK_TAP_BASELINE_SHIFT;
    if (t->have_prev && index - t->prev_index > 1u) {
        t->open = false;
        t->lag = 0;
        if (index - t->prev_index > settle) t->have_base = false;
        t->settling = true;
        t->settle_until = index + settle;
    }
    if (t->settling && (int32_t)(index - t->settle_until) >= 0) t->settling = false;
    t->have_prev = true;
    t->prev_index = index;

    if (gyro_max_rads > RK_TAP_MAX_GYRO_RADS) {
        t->have_fast = true;
        t->last_fast = index;
    }
    const bool busy = within(t->have_fast, t->last_fast, index, SAMPLES(RK_TAP_SWING_HOLD_MS)) ||
                      within(t->have_hit, t->last_hit, index, SAMPLES(RK_TAP_RALLY_HOLD_MS));
    if (busy && t->count > 0) { /* a swing or hit while a gesture is open drops it */
        t->rejected += t->count;
        t->count = 0;
    }

    float a_mg[3], peak = 0.0f;
    for (int i = 0; i < 3; i++) a_mg[i] = accel_mps2[i] / RK_STANDARD_GRAVITY * 1000.0f;
    if (jolt_step(t, index, a_mg, &peak)) {
        if (peak > (float)RK_TAP_MAX_JOLT_MG) {
            /* a ball impact the impact detector may have missed (a light volley has no fast swing): it starts the
             * rally hold too, so its ring-down is not read as taps (room_labeled_22, hit 10) */
            t->rejected++;
            if (t->count > 0) {
                t->rejected += t->count;
                t->count = 0;
            }
            rk_tap_note_hit(t, index);
        } else if (busy) {
            t->rejected++;
        } else if (t->overflow) { /* more taps in a burst already refused: it ends when the gap does */
            t->rejected++;
            t->last_tap = index;
        } else {
            const uint8_t side = jolt_side(t->peak_d_mg);
            t->side = t->count == 0 ? side : (t->side == side ? side : (uint8_t)RK_TAP_SIDE_UNKNOWN);
            t->count++;
            t->last_tap = index;
            if (t->count > RK_TAP_MAX_GESTURE) { /* refused whole, not cut down to a triple */
                t->rejected += t->count;
                t->count = 0;
                t->overflow = true;
            }
        }
    }
    if (t->overflow && (uint32_t)(index - t->last_tap) > SAMPLES(RK_TAP_GAP_MS)) t->overflow = false;
    if (t->count > 0 && (uint32_t)(index - t->last_tap) > SAMPLES(RK_TAP_GAP_MS)) {
        ev->count = t->count;
        ev->side = t->side;
        ev->last_tap_index = t->last_tap;
        t->gestures++;
        t->count = 0;
        return true;
    }
    return false;
}
