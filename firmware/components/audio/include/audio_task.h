/* The audio task (ESP-IDF only): boot byte-order check, then one DMA frame at a time -> clip count -> trigger ->
 * the sample index of the trigger onto `mic_out` (a queue of uint32_t, read by the pipeline). */
#ifndef AUDIO_TASK_H
#define AUDIO_TASK_H

#include <stdbool.h>
#include <stdint.h>

#include "events.h"
#include "inmp441.h"

typedef struct {
    inmp_status_t format;  /* boot check result (FW-6: reported in status) */
    uint32_t frames;
    uint32_t clipped;      /* samples at full scale since boot */
    uint32_t triggers;
    uint32_t lost;         /* triggers the queue or the clock refused */
} audio_stats_t;

/* `index_at` turns an esp_timer time into the IMU sample index (false before sampling started). */
bool audio_task_start(evq_t *mic_out, bool (*index_at)(int64_t us, uint32_t *index), unsigned priority);

audio_stats_t audio_task_stats(void);

#endif /* AUDIO_TASK_H */
