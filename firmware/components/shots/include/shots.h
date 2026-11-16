/* A finished impact window -> ShotSummary + backlog record (FW-10, FW-11, FW-15). Pure, host-tested.
 * The summary states only what the racket knows: the shot analysis (firmware task 13) is `available` only when
 * core's rk_shot_analyze accepted the window and every value fits its field, otherwise `not_available`; ball speed,
 * spin and impact location are estimates (see rk/shot.h). The sweet-spot result is `not_available` until the audio
 * model lands. Time is wall clock once the app has sent SetTime, boot-relative before. */
#ifndef SHOTS_H
#define SHOTS_H

#include <stdbool.h>
#include <stdint.h>

#include "link_sm.h"
#include "pipeline.h"
#include "tb_proto/tb_proto.h"

typedef struct {
    bool time_set;           /* SetTime received this boot */
    uint64_t unix_ms_at_set; /* the app's clock ... */
    uint32_t uptime_ms_at_set; /* ... and our uptime when it arrived */
} shots_clock_t;

typedef struct {
    uint32_t shot_id;          /* link_shot_id(boot, n) */
    uint32_t impact_uptime_ms; /* racket uptime of the impact sample */
    uint32_t config_crc;       /* fwconfig crc in force */
    bool mic_clipped;          /* the mic clipped around the impact */
    uint32_t compute_us;       /* time spent on this shot on the racket */
} shots_ctx_t;

void shots_clock_set(shots_clock_t *c, uint64_t unix_ms, uint32_t uptime_ms);

void shots_make_summary(const pipe_window_info_t *w, const shots_ctx_t *ctx, const shots_clock_t *clock,
                        tb_shot_summary_t *out);

/* Summary + window counts -> backlog payload (link_pack_shot). Returns the length or -1. */
int shots_pack(const pipe_window_info_t *w, const pipe_window_t *counts, const rk_scales_t *scales,
               const shots_ctx_t *ctx, const shots_clock_t *clock, uint8_t *out, size_t cap);

#endif /* SHOTS_H */
