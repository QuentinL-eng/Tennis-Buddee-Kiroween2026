/* Firmware pipeline task body. See pipeline.h. */
#include "pipeline.h"

#include <string.h>

static void emit(pipe_t *p, const pipe_event_t *ev)
{
    if (evq_send(p->cfg.out, ev, 0)) return;
    p->stats.events_lost++;
    /* a lost window event must not leak its slot */
    if (ev->kind == PIPE_EV_WINDOW && ev->u.window.slot != PIPE_NO_SLOT) {
        uint8_t slot = ev->u.window.slot;
        (void)evq_send(p->cfg.free_slots, &slot, 0);
    }
}

/* A zero, negative or NaN scale would turn every sample into a wrong number; refuse it (principle: never invent). */
static bool scales_ok(const rk_scales_t *s)
{
    return s->accel_mps2_per_count > 0.0f && s->gyro_rads_per_count > 0.0f && s->highg_mps2_per_count > 0.0f;
}

bool pipe_restart(pipe_t *p, const rk_scales_t *scales)
{
    if (p == NULL || scales == NULL || !scales_ok(scales)) return false;
    if (rk_pipeline_init(&p->core, scales, p->cfg.matrix) != RK_OK) return false;
    p->cfg.scales = *scales;
    p->last_impact = (rk_impact_t){ 0 };
    return true;
}

bool pipe_init(pipe_t *p, const pipe_cfg_t *cfg)
{
    if (p == NULL || cfg == NULL || cfg->in == NULL || cfg->out == NULL || cfg->free_slots == NULL ||
        cfg->windows == NULL) {
        return false;
    }
    memset(p, 0, sizeof *p);
    p->cfg = *cfg;
    if (p->cfg.profile.effective_radius_m == 0.0f) rk_shot_profile_default(&p->cfg.profile); /* left unset */
    if (!pipe_restart(p, &cfg->scales)) return false;
    for (uint8_t s = 0; s < PIPE_WINDOW_SLOTS; s++) {
        if (!evq_send(cfg->free_slots, &s, 0)) return false; /* free-slot queue too small or not empty */
    }
    return true;
}

static void window_ready(pipe_t *p, uint32_t index)
{
    const rk_window_t *w = &p->core.window;
    pipe_event_t ev = { .kind = PIPE_EV_WINDOW, .index = index };
    ev.u.window = (pipe_window_info_t){
        .impact = p->last_impact,
        .first_index = w->first_index,
        .missing = w->missing,
        .saturation = w->saturation,
        .slot = PIPE_NO_SLOT,
    };
    /* FW-10: the shot analysis is core's, on the window core just built and the orientation it kept */
    ev.u.window.shot_status = p->core.window_have_q
        ? rk_shot_analyze(w, &p->core.frame, &p->core.window_q, &p->cfg.profile, &ev.u.window.shot)
        : RK_ERR_NO_DATA;
    uint8_t slot;
    if (evq_receive(p->cfg.free_slots, &slot, 0) && slot < PIPE_WINDOW_SLOTS) {
        ev.u.window.slot = slot;
        ev.u.window.clamped = rk_window_pack(w, &p->cfg.scales, p->cfg.windows[slot].counts);
    } else {
        p->stats.windows_lost++;
    }
    emit(p, &ev);
}

/* event order per sample matches replay/FORMAT.md */
static void handle(pipe_t *p, const rk_pipeline_events_t *ev, uint32_t index)
{
    if (ev->orient_restarted) emit(p, &(pipe_event_t){ .kind = PIPE_EV_RESTART, .index = index });
    if (ev->impact) {
        p->last_impact = ev->impact_event;
        pipe_event_t e = { .kind = PIPE_EV_IMPACT, .index = index };
        e.u.impact = ev->impact_event;
        emit(p, &e);
    }
    if (ev->window_ready) window_ready(p, index);
    if (ev->window_dropped) emit(p, &(pipe_event_t){ .kind = PIPE_EV_DROPPED, .index = index });
    if (ev->tap) {
        pipe_event_t e = { .kind = PIPE_EV_TAP, .index = index };
        e.u.tap = ev->tap_event;
        p->stats.taps++;
        emit(p, &e);
    }
}

static void feed_one(pipe_t *p, const pipe_sample_t *in)
{
    rk_pipeline_events_t ev;
    if (rk_pipeline_feed(&p->core, in->index, &in->s, &ev) != RK_OK) {
        p->stats.refused++;
        return;
    }
    p->stats.samples++;
    handle(p, &ev, in->index);
    if (p->cfg.pose_every != 0u && in->index % p->cfg.pose_every == 0u) {
        pipe_event_t e = { .kind = PIPE_EV_POSE, .index = in->index };
        e.u.q = p->core.orient.q;
        emit(p, &e);
    }
}

uint32_t pipe_step(pipe_t *p, uint32_t max_samples)
{
    uint32_t mic;
    while (p->cfg.mic_in != NULL && evq_receive(p->cfg.mic_in, &mic, 0)) {
        rk_pipeline_events_t ev;
        rk_pipeline_mic(&p->core, mic, &ev);
        p->stats.mic_triggers++;
        handle(p, &ev, mic);
    }
    uint32_t n = 0;
    pipe_sample_t s;
    while (n < max_samples && ringbuf_pop(p->cfg.in, &s)) {
        feed_one(p, &s);
        n++;
    }
    return n;
}

pipe_stats_t pipe_stats(const pipe_t *p)
{
    return p->stats;
}
