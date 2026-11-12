/* Reset reason, boot counter and crash log (FW-26, FW-27).
 * Where the facts come from:
 *   - reset reason: esp_reset_reason() at boot, mapped to the protocol's ResetReason;
 *   - task and PC: the ESP-IDF core dump summary in the coredump partition (panics and task-watchdog panics);
 *   - uptime: a heartbeat the firmware writes to RTC no-init memory every second, which survives a reset but not
 *     a power cut (so a brown-out may have no uptime).
 * Unknown values are never guessed: pc 0 = no core dump, uptime_ms UINT32_MAX = no heartbeat, empty task name.
 * The record of the last abnormal reset lives in NVS (kvstore) until the next one replaces it. Pure logic,
 * host-tested; crashlog_esp.c gathers the inputs on the racket. */
#ifndef CRASHLOG_H
#define CRASHLOG_H

#include <stdbool.h>
#include <stdint.h>

#include "kvstore.h"
#include "tb_proto/tb_proto.h"

#define CRASHLOG_UPTIME_UNKNOWN UINT32_MAX

typedef struct {
    uint32_t magic;     /* CRASHLOG_HB_MAGIC when written by this firmware */
    uint32_t uptime_ms;
    uint32_t check;     /* ~(magic ^ uptime_ms): RTC memory after a power cut is random */
} crash_heartbeat_t;

typedef struct {
    bool valid;         /* a core dump from the crash that caused this reset */
    char task[16];
    uint32_t pc;
} crash_dump_t;

typedef struct {
    tb_reset_reason_t reason;
    uint32_t boot_count;       /* this boot, counting from 1 */
    bool crash_log_available;
    bool recorded;             /* this boot wrote a new record */
} crash_boot_t;

/* esp_reset_reason_t value -> protocol reason (values 0-9 are the same numbers; later ones are folded). */
tb_reset_reason_t crashlog_reason_from_idf(int idf_reason);

/* Panics, watchdogs and brown-outs: the resets a crash record is written for. */
bool crashlog_is_abnormal(tb_reset_reason_t r);

void crashlog_heartbeat(crash_heartbeat_t *hb, uint32_t uptime_ms);

/* Once per boot: count the boot, record an abnormal reset, then clear the heartbeat. KV_OK or the kvstore error
 * (out is filled either way). */
int crashlog_boot(const kvstore_t *kv, tb_reset_reason_t reason, crash_heartbeat_t *hb, const crash_dump_t *dump,
                  crash_boot_t *out);

/* The stored record, or entry tag EMPTY. */
int crashlog_read(const kvstore_t *kv, tb_crash_log_t *out);

#endif /* CRASHLOG_H */
