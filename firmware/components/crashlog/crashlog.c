/* Crash log logic. See crashlog.h. */
#include "crashlog.h"

#include <string.h>

#define CRASHLOG_HB_MAGIC 0x54424842u /* "TBHB" */
#define KEY_BOOTS "boots"
#define KEY_CRASH "crash"

tb_reset_reason_t crashlog_reason_from_idf(int r)
{
    if (r >= 0 && r <= (int)TB_RESET_REASON_BROWNOUT) return (tb_reset_reason_t)r; /* same numbering (0-9) */
    switch (r) {
    case 11: /* ESP_RST_USB: reset by the USB serial/JTAG peripheral (flashing, monitor) */
    case 12: /* ESP_RST_JTAG */
        return TB_RESET_REASON_EXTERNAL;
    case 14: /* ESP_RST_PWR_GLITCH */
        return TB_RESET_REASON_BROWNOUT;
    case 15: /* ESP_RST_CPU_LOCKUP */
        return TB_RESET_REASON_PANIC;
    default: /* SDIO, eFuse error, anything newer */
        return TB_RESET_REASON_UNKNOWN;
    }
}

bool crashlog_is_abnormal(tb_reset_reason_t r)
{
    switch (r) {
    case TB_RESET_REASON_PANIC:
    case TB_RESET_REASON_INT_WATCHDOG:
    case TB_RESET_REASON_TASK_WATCHDOG:
    case TB_RESET_REASON_OTHER_WATCHDOG:
    case TB_RESET_REASON_BROWNOUT:
        return true;
    default:
        return false;
    }
}

void crashlog_heartbeat(crash_heartbeat_t *hb, uint32_t uptime_ms)
{
    hb->magic = CRASHLOG_HB_MAGIC;
    hb->uptime_ms = uptime_ms;
    hb->check = ~(CRASHLOG_HB_MAGIC ^ uptime_ms);
}

static bool heartbeat_valid(const crash_heartbeat_t *hb)
{
    return hb->magic == CRASHLOG_HB_MAGIC && hb->check == ~(CRASHLOG_HB_MAGIC ^ hb->uptime_ms);
}

int crashlog_boot(const kvstore_t *kv, tb_reset_reason_t reason, crash_heartbeat_t *hb, const crash_dump_t *dump,
                  crash_boot_t *out)
{
    memset(out, 0, sizeof *out);
    out->reason = reason;
    int err = KV_OK;

    uint32_t boots = 0;
    size_t len = sizeof boots;
    int st = kv->get(kv->ctx, KEY_BOOTS, &boots, &len);
    if (st != KV_OK || len != sizeof boots) boots = 0; /* first boot, or unreadable: start over, not guess */
    boots++;
    out->boot_count = boots;
    if (kv->set(kv->ctx, KEY_BOOTS, &boots, sizeof boots) != KV_OK) err = KV_ERR;

    if (crashlog_is_abnormal(reason)) {
        tb_crash_log_t log = { .entry = { .tag = TB_CRASH_LOG_ENTRY_RECORD } };
        tb_crash_log_entry_record_t *r = &log.entry.as.record;
        r->reason = reason;
        r->boot_count = boots - 1u; /* the boot that crashed */
        r->uptime_ms = heartbeat_valid(hb) ? hb->uptime_ms : CRASHLOG_UPTIME_UNKNOWN;
        if (dump != NULL && dump->valid) {
            memcpy(r->task_name, dump->task, sizeof r->task_name);
            r->task_name[sizeof r->task_name - 1] = 0;
            r->pc = dump->pc;
        }
        uint8_t buf[TB_CRASH_LOG_MAX_SIZE];
        size_t n = 0;
        if (tb_crash_log_encode(&log, buf, sizeof buf, &n) != TB_OK || kv->set(kv->ctx, KEY_CRASH, buf, n) != KV_OK) {
            err = KV_ERR;
        } else {
            out->recorded = true;
        }
    }
    memset(hb, 0, sizeof *hb); /* a later reset must not reuse this boot's uptime */

    tb_crash_log_t stored;
    out->crash_log_available = crashlog_read(kv, &stored) == KV_OK && stored.entry.tag == TB_CRASH_LOG_ENTRY_RECORD;
    return err;
}

int crashlog_read(const kvstore_t *kv, tb_crash_log_t *out)
{
    memset(out, 0, sizeof *out);
    out->entry.tag = TB_CRASH_LOG_ENTRY_EMPTY;
    uint8_t buf[TB_CRASH_LOG_MAX_SIZE];
    size_t len = sizeof buf;
    const int st = kv->get(kv->ctx, KEY_CRASH, buf, &len);
    if (st == KV_NOT_FOUND) return KV_OK;
    if (st != KV_OK) return st;
    if (tb_crash_log_decode(out, buf, len) != TB_OK) { /* a damaged record is reported as none, not decoded */
        memset(out, 0, sizeof *out);
        out->entry.tag = TB_CRASH_LOG_ENTRY_EMPTY;
        return KV_ERR;
    }
    return KV_OK;
}
