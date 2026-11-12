/* Shot summary assembly. See shots.h. */
#include "shots.h"

#include <string.h>

#include "rk/config.h"
#include "rk/window.h"

void shots_clock_set(shots_clock_t *c, uint64_t unix_ms, uint32_t uptime_ms)
{
    c->time_set = true;
    c->unix_ms_at_set = unix_ms;
    c->uptime_ms_at_set = uptime_ms;
}

void shots_make_summary(const pipe_window_info_t *w, const shots_ctx_t *ctx, const shots_clock_t *clock,
                        tb_shot_summary_t *out)
{
    memset(out, 0, sizeof *out);
    out->shot_id = ctx->shot_id;
    if (clock != NULL && clock->time_set) {
        out->time.tag = TB_SHOT_SUMMARY_TIME_WALL_CLOCK;
        /* signed: a hit can come from before the SetTime arrived */
        const int64_t d = (int64_t)ctx->impact_uptime_ms - (int64_t)clock->uptime_ms_at_set;
        out->time.as.wall_clock.unix_ms = (uint64_t)((int64_t)clock->unix_ms_at_set + d);
    } else {
        out->time.tag = TB_SHOT_SUMMARY_TIME_BOOT_RELATIVE;
        out->time.as.boot_relative.uptime_ms = ctx->impact_uptime_ms;
    }
    out->detector = w->impact.detector == RK_DETECTOR_MIC_CONFIRMED ? TB_DETECTOR_MIC_CONFIRMED : TB_DETECTOR_HIGHG_JUMP;
    out->analysis.tag = TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE; /* task 13: never invent numbers */
    out->accel_saturated = (w->saturation & RK_SAT_ACCEL) != 0;
    out->gyro_saturated = (w->saturation & RK_SAT_GYRO) != 0;
    out->highg_saturated = (w->saturation & RK_SAT_HIGHG) != 0;
    out->mic_clipped = ctx->mic_clipped;
    out->sweet.tag = TB_SHOT_SUMMARY_SWEET_NOT_AVAILABLE;
    out->sample_rate = RK_SAMPLE_RATE_HZ;
    out->window_samples = RK_WINDOW_SAMPLES;
    out->impact_index = RK_WINDOW_PRE_SAMPLES;
    out->window_chunks = LINK_CHUNKS;
    out->window_gap = w->missing != 0;
    out->config_crc = ctx->config_crc;
    out->compute_us = ctx->compute_us;
}

int shots_pack(const pipe_window_info_t *w, const pipe_window_t *counts, const rk_scales_t *scales,
               const shots_ctx_t *ctx, const shots_clock_t *clock, uint8_t *out, size_t cap)
{
    if (w->slot == PIPE_NO_SLOT || counts == NULL) return -1; /* no counts: the shot cannot be delivered whole */
    tb_shot_summary_t s;
    shots_make_summary(w, ctx, clock, &s);
    return link_pack_shot(&s, counts->counts, scales, out, cap);
}
