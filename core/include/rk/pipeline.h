/* The per-sample pipeline (requirements C-13, FW-10): sensor sample -> history -> racket frame -> orientation ->
 * impact detection -> impact window. The firmware pipeline task and every fixture replay (C, Python, Swift) call
 * this one function, so their outputs are identical by construction. */
#ifndef RK_PIPELINE_H
#define RK_PIPELINE_H

#include <stdbool.h>
#include <stdint.h>

#include "rk/frame.h"
#include "rk/impact.h"
#include "rk/orient.h"
#include "rk/status.h"
#include "rk/tap.h"
#include "rk/units.h"
#include "rk/window.h"

#define RK_PIPELINE_Q_RING 32 /* orientations kept: a mic-confirmed impact is reported up to 20 samples late */
#define RK_PIPELINE_Q_LEAD 3  /* orientation taken this many samples before the impact sample */

typedef struct {
    rk_scales_t scales;
    rk_tap_t tap;
    rk_frame_t frame;
    rk_orient_t orient;
    rk_impact_det_t impact;
    rk_history_t history; /* sensor frame, as sent in WindowChunks */
    bool have_prev;
    uint32_t prev_index;
    bool pending;          /* an impact is waiting for its post-impact samples */
    rk_impact_t pending_impact;
    rk_window_t window;    /* valid after an event with window_ready */
    /* orientation of the last RK_PIPELINE_Q_RING samples, so the shot analysis gets the orientation just before
     * contact (impact sample - 3, as the old analyser used) even when the impact is reported late */
    rk_quat_t q_ring[RK_PIPELINE_Q_RING];
    uint32_t q_index[RK_PIPELINE_Q_RING];
    bool q_valid[RK_PIPELINE_Q_RING];
    rk_quat_t pending_q;
    bool pending_have_q;
    rk_quat_t window_q;    /* valid with window: orientation just before contact */
    bool window_have_q;    /* false when that sample's orientation was not kept (a gap or too old) */
} rk_pipeline_t;

typedef struct {
    bool impact;            /* impact detected at this step (see `impact_event`) */
    rk_impact_t impact_event;
    bool window_ready;      /* p->window now holds the window of the last impact */
    bool window_dropped;    /* a gap destroyed the pending window's samples */
    bool orient_restarted;  /* orientation (re)started from gravity: first sample or a gap */
    bool tap;               /* a tap gesture completed at this step (see `tap_event`) */
    rk_tap_event_t tap_event;
} rk_pipeline_events_t;

/* `scales` are the sensor sensitivities (for saturation flags); `matrix` is the sensor-to-racket calibration. */
rk_status_t rk_pipeline_init(rk_pipeline_t *p, const rk_scales_t *scales, const float matrix[9]);

/* Feed one SI sample in the SENSOR frame at running sample index `index` (strictly increasing; a jump is a gap).
 * dt for the orientation filter comes from the index step at RK_SAMPLE_RATE_HZ. */
rk_status_t rk_pipeline_feed(rk_pipeline_t *p, uint32_t index, const rk_sample_t *sensor, rk_pipeline_events_t *ev);

/* Report a mic trigger at sample `index`. */
void rk_pipeline_mic(rk_pipeline_t *p, uint32_t index, rk_pipeline_events_t *ev);

#endif /* RK_PIPELINE_H */
