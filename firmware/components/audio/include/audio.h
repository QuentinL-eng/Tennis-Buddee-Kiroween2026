/* Audio (FW-6, FW-11): mic frames -> hit triggers for the pipeline.
 * A frame triggers when its loudest sample is above RK_MIC_TRIGGER_COUNTS AND at least
 * RK_MIC_TRIGGER_FLOOR_RATIO times the running noise floor, and the last trigger is RK_MIC_REFRACTORY_MS old.
 * The trigger time is the first sample over the trigger level (the onset), not the peak. The pipeline only counts a
 * trigger as a hit when a small high-g jump confirms it (rk_impact_mic), so a loud voice alone is never a shot.
 * The thresholds are assumed until fitted on recordings (config.h). Pure logic, host-tested; audio_task.c is the
 * ESP-IDF task. */
#ifndef AUDIO_H
#define AUDIO_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    uint32_t floor;            /* running noise floor: average frame peak of non-trigger frames */
    bool have_floor;
    bool have_last;
    int64_t last_us;           /* time of the last trigger */
    uint32_t triggers;
    uint32_t frames;
} mic_trig_t;

void mic_trig_init(mic_trig_t *t);

/* DC blocker before the trigger: the mic on this PCB carries a large offset that drifts for seconds (measured
 * -1e6 counts at 1 s after start). y = x - dc, dc follows x with a ~64 ms time constant at 16 kHz (1/1024 per
 * sample); the first call starts dc at the first sample, so there is no start-up step. In place. */
typedef struct {
    int64_t dc_q10; /* offset x 1024 */
    bool started;
} mic_dc_t;

void mic_dc_remove(mic_dc_t *d, int32_t *x, size_t n);

/* `x`: n 24-bit samples (inmp_convert), sample 0 taken at t0_us. True and *at_us if this frame triggers. */
bool mic_trig_frame(mic_trig_t *t, const int32_t *x, size_t n, int64_t t0_us, int64_t *at_us);

#endif /* AUDIO_H */
