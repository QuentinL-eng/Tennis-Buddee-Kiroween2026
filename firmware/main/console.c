/* Serial diag console. See console.h. */
#include "console.h"

#include <stdarg.h>
#include <stdio.h>
#include <string.h>

#include "audio_task.h"
#include "driver/usb_serial_jtag_vfs.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "storage_esp.h"
#include "bench_gyro_fs.h"
#include "diag.h"
#include "driver/usb_serial_jtag.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "link_ble.h"
#include "link_task.h"
#include "pipeline_task.h"
#include "sampling_task.h"

static const kvstore_t *s_kv;
static crash_boot_t s_boot;
static StaticTask_t s_tcb;
static StackType_t s_stack[4096 / sizeof(StackType_t)];

static void out(void *ctx, const char *text)
{
    (void)ctx;
    fputs(text, stdout);
    fflush(stdout);
}

static void printf_out(diag_print_t print, void *ctx, const char *fmt, ...) __attribute__((format(printf, 3, 4)));
static void printf_out(diag_print_t print, void *ctx, const char *fmt, ...)
{
    char line[160];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(line, sizeof line, fmt, ap);
    va_end(ap);
    print(ctx, line);
}

static void print_stacks(diag_print_t print, void *ctx);

static void cmd_status(const diag_request_t *req, diag_print_t print, void *ctx)
{
    (void)req;
    const sampling_stats_t s = sampling_task_stats();
    const pipe_stats_t p = pipeline_task_stats();
    const audio_stats_t a = audio_task_stats();
    printf_out(print, ctx, "samples %lu  gaps %lu (partial %lu, overruns %lu, ring full %lu)  worst read %lu us\n",
               (unsigned long)s.samples, (unsigned long)s.gap_samples, (unsigned long)s.partial,
               (unsigned long)s.overruns, (unsigned long)s.ring_full, (unsigned long)s.worst_read_us);
    const storage_esp_erase_stats_t e = storage_esp_erase_stats();
    printf_out(print, ctx, "uptime %lu ms  last loss at %lu ms  flash erases %lu, last at %lu ms, worst %lu us\n",
               (unsigned long)(esp_timer_get_time() / 1000), (unsigned long)sampling_task_last_loss_ms(),
               (unsigned long)e.count, (unsigned long)e.last_ms, (unsigned long)e.worst_us);
    printf_out(print, ctx, "pipeline %lu samples, %lu refused, %lu hits, %lu events lost, %lu windows lost\n",
               (unsigned long)p.samples, (unsigned long)p.refused, (unsigned long)link_task_hits(),
               (unsigned long)p.events_lost, (unsigned long)p.windows_lost);
    printf_out(print, ctx, "mic check %d  frames %lu  clipped %lu  triggers %lu (lost %lu, to core %lu)\n",
               (int)a.format, (unsigned long)a.frames, (unsigned long)a.clipped, (unsigned long)a.triggers,
               (unsigned long)a.lost, (unsigned long)p.mic_triggers);
    printf_out(print, ctx, "ble %s, MTU %u, subscribed: shots %d status %d pose %d, buffers free %lu (min %lu)\n",
               link_ble_connected() ? "connected" : "advertising", (unsigned)link_ble_mtu(),
               link_ble_subscribed(TB_CHAR_SHOTS), link_ble_subscribed(TB_CHAR_STATUS),
               link_ble_subscribed(TB_CHAR_POSE), (unsigned long)link_ble_free_buffers(),
               (unsigned long)link_ble_min_free_buffers());
    printf_out(print, ctx, "heap free %lu (min %lu)\n", (unsigned long)esp_get_free_heap_size(),
               (unsigned long)esp_get_minimum_free_heap_size());
    print_stacks(print, ctx);
}

/* Task 22: per-task stack head-room, read by tools/check_task_doc.py against firmware/docs/tasks.md */
static void print_stacks(diag_print_t print, void *ctx)
{
    static const char *const names[] = { "sampling", "pipeline", "audio", "link", "console", "main" };
    print(ctx, "stack free (bytes):");
    for (size_t i = 0; i < sizeof names / sizeof names[0]; i++) {
        TaskHandle_t h = xTaskGetHandle(names[i]);
        if (h == NULL) printf_out(print, ctx, " %s=none", names[i]);
        else printf_out(print, ctx, " %s=%u", names[i], (unsigned)uxTaskGetStackHighWaterMark(h));
    }
    printf_out(print, ctx, "\npipeline worst step %lu us\n", (unsigned long)pipeline_task_worst_step_us());
}

static void cmd_reset_reason(const diag_request_t *req, diag_print_t print, void *ctx)
{
    (void)req;
    printf_out(print, ctx, "reset reason %d, boot %lu\n", (int)s_boot.reason, (unsigned long)s_boot.boot_count);
    tb_crash_log_t log;
    if (crashlog_read(s_kv, &log) != KV_OK || log.entry.tag != TB_CRASH_LOG_ENTRY_RECORD) {
        print(ctx, "crash log: empty\n");
        return;
    }
    const tb_crash_log_entry_record_t *r = &log.entry.as.record;
    char up[16];
    if (r->uptime_ms == CRASHLOG_UPTIME_UNKNOWN) snprintf(up, sizeof up, "unknown");
    else snprintf(up, sizeof up, "%lu ms", (unsigned long)r->uptime_ms);
    printf_out(print, ctx, "crash log: reason %d, task '%s', pc 0x%08lx, uptime %s, boot %lu\n", (int)r->reason,
               (const char *)r->task_name, (unsigned long)r->pc, up, (unsigned long)r->boot_count);
}

static void sweep(lsm_t *imu, void *ctx)
{
    (void)ctx;
    bench_gyro_fs_run(imu, 2);
}

static void cmd_gyro_sweep(const diag_request_t *req, diag_print_t print, void *ctx)
{
    (void)req;
    print(ctx, "gyro sweep: tilt the racket slowly ~90 deg back and forth for 32 s (sampling paused)\n");
    if (!sampling_task_run_exclusive(sweep, NULL)) print(ctx, "gyro sweep: sampling task busy or not running\n");
}

static void console_main(void *arg)
{
    (void)arg;
    static const diag_table_t table = { .handler = {
        [DIAG_STATUS] = cmd_status,
        [DIAG_RESET_REASON] = cmd_reset_reason,
        [DIAG_GYRO_SWEEP] = cmd_gyro_sweep,
    } };
    char line[96];
    size_t n = 0;
    for (;;) {
        uint8_t c;
        if (usb_serial_jtag_read_bytes(&c, 1, portMAX_DELAY) != 1) continue;
        if (c == '\r' || c == '\n') {
            line[n] = 0;
            if (n > 0) diag_dispatch(&table, line, out, NULL);
            n = 0;
        } else if (n + 1 < sizeof line) {
            line[n++] = (char)c;
        }
    }
}

bool console_start(const kvstore_t *kv, const crash_boot_t *boot, unsigned priority)
{
    s_kv = kv;
    s_boot = *boot;
    usb_serial_jtag_driver_config_t cfg = USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT();
    if (usb_serial_jtag_driver_install(&cfg) != ESP_OK) return false;
    usb_serial_jtag_vfs_use_driver(); /* logs and console output share the driver from now on */
    return xTaskCreateStatic(console_main, "console", sizeof s_stack / sizeof s_stack[0], NULL, priority, s_stack,
                             &s_tcb) != NULL;
}
