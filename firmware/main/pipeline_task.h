/* The pipeline task (firmware design: priority below sampling): ring -> pipe_step -> events for the link task. */
#ifndef PIPELINE_TASK_H
#define PIPELINE_TASK_H

#include <stdbool.h>

#include "pipeline.h"

bool pipeline_task_start(const pipe_cfg_t *cfg, unsigned priority);

/* Counters, safe from any task. */
pipe_stats_t pipeline_task_stats(void);
/* Longest single pipe_step (up to 64 samples) since boot, in us (FW-33 timing budget). */
uint32_t pipeline_task_worst_step_us(void);

#endif /* PIPELINE_TASK_H */
