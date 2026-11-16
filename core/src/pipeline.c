#include "rk/pipeline.h"

#include <math.h>
#include <stddef.h>
#include <string.h>

#include "rk/config.h"

static void clear(rk_pipeline_events_t *ev)
{
    memset(ev, 0, sizeof *ev);
}

rk_status_t rk_pipeline_init(rk_pipeline_t *p, const rk_scales_t *scales, const float matrix[9])
{
    if (p == NULL || scales == NULL || matrix == NULL) {
        return RK_ERR_ARG;
    }
    rk_status_t st = rk_frame_init(&p->frame, matrix);
    if (st != RK_OK) {
        return st;
    }
    p->scales = *scales;
    rk_orient_init(&p->orient);
    rk_impact_init(&p->impact);
    rk_history_init(&p->history);
    rk_tap_init(&p->tap);
    p->have_prev = false;
    p->prev_index = 0;
    p->pending = false;
    memset(&p->pending_impact, 0, sizeof p->pending_impact);
    memset(&p->window, 0, sizeof p->window);
    memset(p->q_valid, 0, sizeof p->q_valid);
    p->pending_have_q = false;
    p->window_have_q = false;
    return RK_OK;
}

static void start_window(rk_pipeline_t *p, const rk_impact_t *imp, rk_pipeline_events_t *ev)
{
    ev->impact = true;
    ev->impact_event = *imp;
    p->pending = true;
    p->pending_impact = *imp;
    /* the orientation just before contact: the latest kept sample at or before impact - Q_LEAD */
    const uint32_t want = imp->sample_index - RK_PIPELINE_Q_LEAD;
    p->pending_have_q = false;
    uint32_t best_age = UINT32_MAX;
    for (int k = 0; k < RK_PIPELINE_Q_RING; k++) {
        if (!p->q_valid[k]) continue;
        const uint32_t age = want - p->q_index[k]; /* wraps to huge for samples after `want` */
        if (age < RK_PIPELINE_Q_RING && age < best_age) {
            best_age = age;
            p->pending_q = p->q_ring[k];
            p->pending_have_q = true;
        }
    }
}

static void try_window(rk_pipeline_t *p, rk_pipeline_events_t *ev)
{
    if (!p->pending) {
        return;
    }
    rk_status_t st = rk_window_extract(&p->history, p->pending_impact.sample_index, &p->scales, &p->window);
    if (st == RK_OK) {
        ev->window_ready = true;
        p->pending = false;
        p->window_q = p->pending_q;
        p->window_have_q = p->pending_have_q;
    } else if (st == RK_ERR_TOO_OLD) {
        ev->window_dropped = true;
        p->pending = false;
    }
}

rk_status_t rk_pipeline_feed(rk_pipeline_t *p, uint32_t index, const rk_sample_t *sensor, rk_pipeline_events_t *ev)
{
    if (p == NULL || sensor == NULL || ev == NULL) {
        return RK_ERR_ARG;
    }
    clear(ev);
    if (p->have_prev && (int32_t)(index - p->prev_index) <= 0) {
        return RK_ERR_DT; /* indices must increase */
    }
    const float dt = p->have_prev ? (float)(index - p->prev_index) / (float)RK_SAMPLE_RATE_HZ
                                  : 1.0f / (float)RK_SAMPLE_RATE_HZ;

    rk_sample_t r;
    rk_frame_sample(&p->frame, sensor, &r);
    const float accel[3] = { r.ax, r.ay, r.az };
    const float gyro[3] = { r.gx, r.gy, r.gz };
    rk_status_t st = rk_orient_update(&p->orient, accel, gyro, dt);
    if (st < 0) {
        return st; /* non-finite sample: nothing is recorded */
    }
    ev->orient_restarted = (st == RK_ORIENT_RESTARTED);

    rk_history_push(&p->history, index, sensor);
    p->have_prev = true;
    p->prev_index = index;
    const uint32_t slot = index % RK_PIPELINE_Q_RING;
    p->q_ring[slot] = p->orient.q;
    p->q_index[slot] = index;
    p->q_valid[slot] = true;

    rk_impact_t imp;
    if (rk_impact_feed(&p->impact, index, &r, &imp)) {
        start_window(p, &imp, ev);
        rk_tap_note_hit(&p->tap, imp.sample_index);
    }
    try_window(p, ev);

    const float gmax = fmaxf(fabsf(r.gx), fmaxf(fabsf(r.gy), fabsf(r.gz)));
    ev->tap = rk_tap_feed(&p->tap, index, accel, gmax, &ev->tap_event);
    return RK_OK;
}

void rk_pipeline_mic(rk_pipeline_t *p, uint32_t index, rk_pipeline_events_t *ev)
{
    clear(ev);
    rk_impact_t imp;
    if (rk_impact_mic(&p->impact, index, &imp)) {
        start_window(p, &imp, ev);
        rk_tap_note_hit(&p->tap, imp.sample_index);
        try_window(p, ev);
    }
}
