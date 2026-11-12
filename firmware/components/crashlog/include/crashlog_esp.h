/* Crash log on the racket (ESP-IDF only): gathers the reset reason, core dump summary and RTC heartbeat for
 * crashlog_boot(). See crashlog.h. */
#ifndef CRASHLOG_ESP_H
#define CRASHLOG_ESP_H

#include "crashlog.h"

/* Call once at boot, after the kvstore is up. Erases the core dump once its summary is recorded. */
int crashlog_esp_boot(const kvstore_t *kv, crash_boot_t *out);

/* Call about once a second from any task: keeps the uptime a later crash record will carry. */
void crashlog_esp_tick(void);

#endif /* CRASHLOG_ESP_H */
