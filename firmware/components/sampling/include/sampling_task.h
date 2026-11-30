/* The sampling task (ESP-IDF only): every RK_SAMPLING_DRAIN_MS it drains the IMU FIFO into the ring and does
 * nothing else (FW-8). Highest application priority (firmware/docs/tasks.md). */
#ifndef SAMPLING_TASK_H
#define SAMPLING_TASK_H

#include <stdbool.h>

#include "lsm6dsv320x.h"
#include "ringbuf.h"
#include "sampling.h"

/* `imu` must be streaming (lsm_init OK). The task owns `imu` from now on. */
bool sampling_task_start(lsm_t *imu, ringbuf_t *ring, ext_store_t *ext, unsigned priority);

/* Bench and diag only (e.g. the ADR 0004 gyro sweep): run fn with the IMU inside the sampling task, then
 * re-initialise the IMU and carry on. Blocks the caller until done. Samples missed meanwhile are a counted gap. */
bool sampling_task_run_exclusive(void (*fn)(lsm_t *imu, void *ctx), void *ctx);

/* The IMU sample index at esp_timer time `us` (the clock the mic trigger uses). False before the first sample. */
bool sampling_task_index_at(int64_t us, uint32_t *index);

/* The racket uptime (ms) of sample `index`, from the same anchor. False before the first sample. */
bool sampling_task_uptime_ms_of(uint32_t index, uint32_t *uptime_ms);

/* A consistent copy of the counters, safe from any task (Status, diag). */
sampling_stats_t sampling_task_stats(void);

/* Diag: uptime (ms) of the last drain that saw a FIFO overrun or a gap, 0 if none yet. */
uint32_t sampling_task_last_loss_ms(void);

#endif /* SAMPLING_TASK_H */
