/* Impact detection (requirements C-7, C-8). Two detectors share one refractory period so a hit is reported once:
 *   high-g jump:   |h[n] - h[n-1]| > RK_IMPACT_JUMP_MPS2 while the racket was swinging (|gyro| of the sample
 *                  before the jump > RK_IMPACT_GYRO_GATE_RADS);
 *   mic confirmed: a mic trigger and a smaller jump (> RK_MIC_CONFIRM_JUMP_MPS2) within RK_MIC_CONFIRM_SAMPLES
 *                  of each other, in either order, and the racket moved (|gyro| > RK_MIC_SWING_GATE_RADS on some
 *                  sample in the RK_MIC_SWING_LOOKBACK_SAMPLES before the jump). The gate is far below the
 *                  high-g one, so blocks and soft volleys still count, but a tap on a still racket does not.
 * Sample indices are the sampler's running counter; a missing index is a gap and no jump is measured across it. */
#ifndef RK_IMPACT_H
#define RK_IMPACT_H

#include <stdbool.h>
#include <stdint.h>

#include "rk/units.h"

/* Values match the protocol's Detector enum. */
typedef enum {
    RK_DETECTOR_HIGHG_JUMP = 0,
    RK_DETECTOR_MIC_CONFIRMED = 1
} rk_detector_t;

typedef struct {
    uint32_t sample_index; /* the sample where the high-g step landed */
    rk_detector_t detector;
    float jump_mps2;       /* size of that step */
} rk_impact_t;

/* State; fields are private to impact.c but public so callers can allocate it statically. */
typedef struct {
    bool have_prev;
    uint32_t prev_index;
    float prev_h[3];
    float prev_gyro_rads;
    bool in_refractory;
    uint32_t refractory_until; /* first index allowed to fire again */
    bool have_small_jump;
    uint32_t small_jump_index;
    float small_jump;
    bool small_jump_moving;    /* the racket had moved (mic swing gate) before that small jump */
    bool have_moving;
    uint32_t last_moving_index; /* last sample with |gyro| > RK_MIC_SWING_GATE_RADS */
    bool mic_pending;
    uint32_t mic_until;        /* last index a jump may confirm the pending mic trigger */
} rk_impact_det_t;

void rk_impact_init(rk_impact_det_t *d);

/* Feed one sample (SI, any frame). Returns true and fills *out when an impact is detected at this sample. */
bool rk_impact_feed(rk_impact_det_t *d, uint32_t index, const rk_sample_t *s, rk_impact_t *out);

/* Report a mic trigger at sample `index`. Returns true and fills *out if a recent small jump confirms it now;
 * otherwise the trigger waits RK_MIC_CONFIRM_SAMPLES for a jump in rk_impact_feed. */
bool rk_impact_mic(rk_impact_det_t *d, uint32_t index, rk_impact_t *out);

#endif /* RK_IMPACT_H */
