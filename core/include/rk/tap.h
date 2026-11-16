/* Handle tap gestures (requirement FW-12, firmware task 14): single, double and triple taps on the handle.
 *
 * Ported once from the old firmware's tapStep (grouping) and single-jolt detector (reference only, no code copied).
 * Two stages:
 *   1. jolt detector: the low-g vector leaves its slowly moving resting baseline by more than RK_TAP_TRIGGER_MG
 *      and is quiet again within RK_TAP_MAX_LEN_SAMPLES; a refractory time follows.
 *   2. gesture grouping: jolts joined by gaps under RK_TAP_GAP_MS form one gesture, emitted once the gap has passed.
 *      A jolt is NOT a tap (and an open gesture is dropped) while a swing is under way (any gyro axis over
 *      RK_TAP_MAX_GYRO_RADS, plus RK_TAP_SWING_HOLD_MS of calm after), within RK_TAP_RALLY_HOLD_MS of a ball hit,
 *      or when it is bigger than RK_TAP_MAX_JOLT_MG (a ball impact near the 16 g rail).
 * Gestures of more than RK_TAP_MAX_GESTURE taps are refused (counted), not cut down to a triple.
 * All thresholds are the old tuning (assumed, config.h); there are no labelled gesture recordings yet.
 * Tap LOCATION is a separate, later feature and is not here. State is caller-owned; no heap. */
#ifndef RK_TAP_H
#define RK_TAP_H

#include <stdbool.h>
#include <stdint.h>

typedef struct {
    bool have_base;
    float base_mg[3];          /* resting baseline of the low-g vector */
    bool open;                 /* a jolt is in progress */
    int lag;                   /* samples since it opened */
    float peak_mg;             /* its largest deviation */
    bool have_end;
    uint32_t last_end;         /* index where the last jolt ended (refractory) */
    bool have_fast;
    uint32_t last_fast;        /* last sample with a fast gyro axis */
    bool have_hit;
    uint32_t last_hit;         /* last ball hit */
    uint8_t count;             /* taps in the open gesture */
    bool overflow;             /* the burst already has more taps than any gesture: refuse the rest of it too */
    uint32_t last_tap;         /* index of the last accepted tap */
    bool have_prev;
    uint32_t prev_index;
    bool settling;             /* after a gap: no jolt may open until settle_until */
    uint32_t settle_until;
    uint32_t gestures, rejected; /* diagnostics: gestures emitted; jolts or gestures refused */
} rk_tap_t;

typedef struct {
    uint8_t count;             /* 1 = single, 2 = double, 3 = triple */
    uint32_t last_tap_index;   /* sample index where the last tap of the gesture ended */
} rk_tap_event_t;

void rk_tap_init(rk_tap_t *t);

/* Tell the detector a ball hit happened at `index` (taps are refused for RK_TAP_RALLY_HOLD_MS after it). */
void rk_tap_note_hit(rk_tap_t *t, uint32_t index);

/* Feed one sample at running index `index` (strictly increasing; a jump is a gap). `accel_mps2` is the low-g vector
 * (m/s2, any fixed frame), `gyro_max_rads` the largest absolute gyro axis. Returns true and fills *ev when this
 * sample completes a gesture. */
bool rk_tap_feed(rk_tap_t *t, uint32_t index, const float accel_mps2[3], float gyro_max_rads, rk_tap_event_t *ev);

#endif /* RK_TAP_H */
