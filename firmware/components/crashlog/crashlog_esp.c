/* Crash log inputs on the racket. See crashlog_esp.h. */
#include "crashlog_esp.h"

#include <string.h>

#include "esp_attr.h"
#include "esp_core_dump.h"
#include "esp_log.h"
#include "esp_system.h"
#include "esp_timer.h"

static const char *TAG = "crashlog";
static RTC_NOINIT_ATTR crash_heartbeat_t s_hb; /* survives a reset, random after a power cut */

int crashlog_esp_boot(const kvstore_t *kv, crash_boot_t *out)
{
    crash_dump_t dump = { 0 };
    esp_core_dump_summary_t sum;
    const esp_err_t chk = esp_core_dump_image_check();
    if (chk == ESP_OK && esp_core_dump_get_summary(&sum) == ESP_OK) {
        dump.valid = true;
        memcpy(dump.task, sum.exc_task, sizeof dump.task);
        dump.task[sizeof dump.task - 1] = 0;
        dump.pc = sum.exc_pc;
    } else if (chk != ESP_ERR_NOT_FOUND) {
        esp_core_dump_image_erase(); /* garbage (e.g. left by an older firmware): clear it so it is not read again */
    }
    const tb_reset_reason_t reason = crashlog_reason_from_idf((int)esp_reset_reason());
    /* a core dump left from an older crash belongs to that crash, not to a normal reset */
    const int st = crashlog_boot(kv, reason, &s_hb, crashlog_is_abnormal(reason) ? &dump : NULL, out);
    if (dump.valid && st == KV_OK) esp_core_dump_image_erase();
    ESP_LOGI(TAG, "boot %u, reset reason %d%s", (unsigned)out->boot_count, (int)reason,
             out->recorded ? ", crash recorded" : "");
    return st;
}

void crashlog_esp_tick(void)
{
    crashlog_heartbeat(&s_hb, (uint32_t)(esp_timer_get_time() / 1000));
}
