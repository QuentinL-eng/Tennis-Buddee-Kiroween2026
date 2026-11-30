/* The link task: the one owner of the backlog and the BLE link (FW-13..FW-25).
 * pipeline events -> shots (backlog) -> link_sm -> BLE; control writes -> commands; Status reads and notifies. */
#ifndef LINK_TASK_H
#define LINK_TASK_H

#include <stdbool.h>
#include <stdint.h>

#include "crashlog.h"
#include "extension.h"
#include "fwconfig.h"
#include "kvstore.h"
#include "lsm6dsv320x.h"
#include "pipeline.h"

typedef struct {
    evq_t *events;          /* pipeline output (pipe_event_t) */
    evq_t *free_slots;      /* window slots go back here */
    pipe_window_t *windows;
    rk_scales_t scales;
    const kvstore_t *kv;
    fwconfig_t *config;
    crash_boot_t boot;
    const lsm_t *imu;       /* read-only: reinit count for Status */
    ext_store_t *ext;       /* the raw sample store the sampling task fills (raw_debug extension, capture CAP-37) */
} link_task_cfg_t;

bool link_task_start(const link_task_cfg_t *cfg, unsigned priority);

uint32_t link_task_hits(void);

#endif /* LINK_TASK_H */
