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
#include "rk/units.h"
#include "rk/window.h"

typedef struct {
    rk_scales_t scales;
    rk_frame_t frame;
    rk_orient_t orient;
    rk_impact_det_t impact;
    rk_history_t history; /* sensor frame, as sent in WindowChunks */
    bool have_prev;
    uint32_t prev_index;
    bool pending;          /* an impact is waiting for its post-impact samples */
    rk_impact_t pending_impact;
    rk_window_t window;    /* valid after an event with window_ready */
} rk_pipeline_t;

typedef struct {
    bool impact;            /* impact detected at this step (see `impact_event`) */
    rk_impact_t impact_event;
    bool window_ready;      /* p->window now holds the window of the last impact */
    bool window_dropped;    /* a gap destroyed the pending window's samples */
    bool orient_restarted;  /* orientation (re)started from gravity: first sample or a gap */
} rk_pipeline_events_t;

/* `scales` are the sensor sensitivities (for saturation flags); `matrix` is the sensor-to-racket calibration. */
rk_status_t rk_pipeline_init(rk_pipeline_t *p, const rk_scales_t *scales, const float matrix[9]);

/* Feed one SI sample in the SENSOR frame at running sample index `index` (strictly increasing; a jump is a gap).
 * dt for the orientation filter comes from the index step at RK_SAMPLE_RATE_HZ. */
rk_status_t rk_pipeline_feed(rk_pipeline_t *p, uint32_t index, const rk_sample_t *sensor, rk_pipeline_events_t *ev);

/* Report a mic trigger at sample `index`. */
void rk_pipeline_mic(rk_pipeline_t *p, uint32_t index, rk_pipeline_events_t *ev);

#endif /* RK_PIPELINE_H */
