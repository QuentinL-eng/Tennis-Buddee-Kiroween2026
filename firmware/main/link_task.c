/* Link task. See link_task.h. Over ~300 lines would mean splitting; it is the wiring of five modules. */
#include "link_task.h"

#include <string.h>

#include "audio_task.h"
#include "backlog.h"
#include "commands.h"
#include "esp_log.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "fw_version.h"
#include "link_ble.h"
#include "link_ext.h"
#include "link_sm.h"
#include "rk/version.h"
#include "sampling_task.h"
#include "shots.h"
#include "storage_esp.h"

#define PERIOD_MS 5u
#define ERASE_GAP_MS 100u /* at most one flash sector erase per 100 ms: the IMU FIFO empties in between */
#define STATUS_EVERY_MS 1000u

static const char *TAG = "link";
static link_task_cfg_t s_cfg;
static storage_t s_flash;
static backlog_t s_backlog;
static link_sm_t s_link;
static uint32_t s_last_erase_ms; /* link task only */
static link_ext_t s_ext;
static shots_clock_t s_clock;
static cmd_ctx_t s_cmd;
static evq_t s_cmdq;
static link_ble_cmd_t s_cmd_store[4];
static uint8_t s_payload[BACKLOG_MAX_PAYLOAD];
static portMUX_TYPE s_mux = portMUX_INITIALIZER_UNLOCKED;
static uint32_t s_hits, s_shots_this_boot, s_last_compute_us;
static uint16_t s_pose_seq;
static uint32_t s_tap_id;
static backlog_stats_t s_bl_snap; /* guarded by s_mux, like the two below */
static tb_mode_t s_mode_snap;
static bool s_time_set_snap;

static void snapshot(void)
{
    const backlog_stats_t bl = backlog_stats(&s_backlog);
    taskENTER_CRITICAL(&s_mux);
    s_bl_snap = bl;
    s_mode_snap = s_cmd.mode;
    s_time_set_snap = s_clock.time_set;
    taskEXIT_CRITICAL(&s_mux);
}
static StaticTask_t s_tcb;
static StackType_t s_stack[6144 / sizeof(StackType_t)];

static uint32_t now_ms(void) { return (uint32_t)(esp_timer_get_time() / 1000); }

static uint32_t s_tx_budget; /* shot packets still allowed this loop (link task only) */

static int tx_shots(void *ctx, const uint8_t *msg, size_t len)
{
    (void)ctx;
    /* Shot traffic leaves RK_LINK_ATT_RESERVED_BUFFERS free for the app's own requests. Without it a backlog of 91
     * shots took every buffer the moment the app subscribed, its Status read and subscriptions then failed
     * (NimBLE ble_att_svr_pkt rc=6, out of memory), the app timed out and reconnected, and no data ever arrived
     * (bench 2026-11-22). A refused send is retried by link_sm. */
    if (link_ble_free_buffers() <= (uint32_t)RK_LINK_ATT_RESERVED_BUFFERS) return 1;
    /* At most RK_LINK_PACKETS_PER_STEP per loop: link_sm sends a whole shot (~25 packets) in one poll otherwise,
     * and while a backlog drains that burst starves the app's own ATT requests (bench 2026-11-22). */
    if (s_tx_budget == 0) return 1;
    s_tx_budget--;
    const link_ble_send_t r = link_ble_send(TB_CHAR_SHOTS, msg, len);
    if (r == LINK_BLE_TOO_LONG) ESP_LOGE(TAG, "message of %u bytes does not fit MTU %u", (unsigned)len, link_ble_mtu());
    return r == LINK_BLE_SENT ? 0 : 1;
}

/* Extension traffic: only while more than RK_EXT_RESERVED_BUFFERS BLE buffers are free, so queued raw blocks can
 * never fill the pool a shot packet, ack, pose or status message needs (CAP-41). */
static int tx_raw(void *ctx, const uint8_t *msg, size_t len)
{
    if (link_ble_free_buffers() <= (uint32_t)RK_EXT_RESERVED_BUFFERS) return 1;
    return tx_shots(ctx, msg, len);
}

static void send_status_msg(const uint8_t *msg, size_t len)
{
    for (int tries = 0; tries < 20 && link_ble_send(TB_CHAR_STATUS, msg, len) == LINK_BLE_BUSY; tries++) {
        vTaskDelay(pdMS_TO_TICKS(2));
    }
}

static size_t read_status(uint8_t *buf, size_t cap)
{
    const sampling_stats_t sm = sampling_task_stats();
    const audio_stats_t au = audio_task_stats();
    /* called from the BLE host task too: link-task state comes from the snapshot the link task keeps */
    taskENTER_CRITICAL(&s_mux);
    const backlog_stats_t bl = s_bl_snap;
    const tb_mode_t mode = s_mode_snap;
    const bool time_set = s_time_set_snap;
    taskEXIT_CRITICAL(&s_mux);
    tb_status_t s = { 0 };
    s.fw_major = FW_VERSION_MAJOR;
    s.fw_minor = FW_VERSION_MINOR;
    s.fw_patch = FW_VERSION_PATCH;
    s.protocol_major = TB_PROTO_MAJOR;
    s.protocol_minor = TB_PROTO_MINOR;
    s.core_version = (uint32_t)rk_core_version();
    s.mode = mode;
    s.reset_reason = s_cfg.boot.reason;
    s.uptime_ms = now_ms();
    s.time_set = time_set;
    s.battery.tag = TB_STATUS_BATTERY_NOT_FITTED; /* FW-7: no divider on this board */
    s.imu_ok = s_cfg.imu->streaming;
    s.imu_reinit_count = (uint16_t)s_cfg.imu->reinit_count;
    s.mic_ok = au.format == INMP_OK;
    s.accel_full_scale = s_cfg.scales.accel_mps2_per_count * 32767.0f; /* the real clip points (ADR 0004) */
    s.gyro_full_scale = s_cfg.scales.gyro_rads_per_count * 32767.0f;
    s.highg_full_scale = s_cfg.scales.highg_mps2_per_count * 32767.0f;
    s.sample_gap_count = sm.gap_samples;
    s.fifo_overrun_count = sm.overruns;
    s.worst_fifo_latency_us = (uint16_t)(sm.worst_read_us > 65535u ? 65535u : sm.worst_read_us);
    s.backlog_ram = (uint8_t)bl.ram;
    s.backlog_flash = (uint16_t)bl.flash;
    s.backlog_dropped = bl.dropped;
    s.backlog_crc_errors = (uint16_t)bl.crc_errors;
    s.last_compute_us = s_last_compute_us;
    s.ble_queue_depth = (uint8_t)evq_count(s_cfg.events);
    s.ble_queue_max = (uint8_t)evq_high_water(s_cfg.events);
    s.config_crc = s_cfg.config->crc;
    s.crash_log_available = s_cfg.boot.crash_log_available;
    size_t n = 0;
    return tb_status_encode(&s, buf, cap, &n) == TB_OK ? n : 0;
}

static void on_window(const pipe_event_t *ev)
{
    const pipe_window_info_t *w = &ev->u.window;
    const int64_t t0 = esp_timer_get_time();
    uint32_t up = 0;
    (void)sampling_task_uptime_ms_of(w->impact.sample_index, &up);
    const shots_ctx_t ctx = { .shot_id = link_shot_id((uint16_t)s_cfg.boot.boot_count, (uint16_t)s_shots_this_boot++),
                              .impact_uptime_ms = up, .config_crc = s_cfg.config->crc,
                              .mic_clipped = false, /* per-shot clipping arrives with the audio model */
                              .compute_us = s_last_compute_us };
    const int len = w->slot == PIPE_NO_SLOT ? -1
                    : shots_pack(w, &s_cfg.windows[w->slot], &s_cfg.scales, &ctx, &s_clock, s_payload,
                                 sizeof s_payload);
    if (w->slot != PIPE_NO_SLOT) evq_send(s_cfg.free_slots, &w->slot, 0);
    if (len < 0) {
        ESP_LOGW(TAG, "shot %08lx has no window counts: not stored", (unsigned long)ctx.shot_id);
        return;
    }
    const int st = backlog_put(&s_backlog, ctx.shot_id, s_payload, (uint32_t)len);
    /* the shot is stored for delivery: from here the raw extension may use the spare link time around it */
    if (s_cmd.mode == TB_MODE_RAW_DEBUG && s_cfg.ext != NULL) link_ext_on_window(&s_ext, s_cfg.ext, w->impact.sample_index);
    s_last_compute_us = (uint32_t)(esp_timer_get_time() - t0);
    ESP_LOGI(TAG, "shot %08lx stored (%d bytes, backlog %d)", (unsigned long)ctx.shot_id, len, st);
}

static void on_event(const pipe_event_t *ev)
{
    switch (ev->kind) {
    case PIPE_EV_IMPACT: {
        if (s_cfg.ext != NULL) link_ext_on_impact(&s_ext, s_cfg.ext); /* the old extension ends, the new shot comes first */
        taskENTER_CRITICAL(&s_mux);
        const uint32_t n = ++s_hits;
        taskEXIT_CRITICAL(&s_mux);
        ESP_LOGI("hit", "HIT %lu at sample %lu (%s, jump %.0f m/s2)", (unsigned long)n,
                 (unsigned long)ev->u.impact.sample_index,
                 ev->u.impact.detector == RK_DETECTOR_MIC_CONFIRMED ? "mic confirmed" : "high-g",
                 (double)ev->u.impact.jump_mps2);
        break;
    }
    case PIPE_EV_WINDOW: on_window(ev); break;
    case PIPE_EV_DROPPED: ESP_LOGW("hit", "window lost to a gap at %lu", (unsigned long)ev->index); break;
    case PIPE_EV_POSE: {
        if (!link_ble_subscribed(TB_CHAR_POSE)) break;
        tb_pose_t p = { .seq = s_pose_seq++ };
        (void)sampling_task_uptime_ms_of(ev->index, &p.uptime_ms);
        const float q[4] = { ev->u.q.w, ev->u.q.x, ev->u.q.y, ev->u.q.z };
        for (size_t i = 0; i < 4; i++) tb_pose_q_set_si(&p, i, q[i]);
        uint8_t buf[TB_POSE_MAX_SIZE];
        size_t n = 0;
        /* lossy, and only while the reserve is free: a pose stream the radio cannot drain must never take the
         * buffers that ATT replies (the status read, subscriptions) need */
        if (tb_pose_encode(&p, buf, sizeof buf, &n) == TB_OK &&
            link_ble_free_buffers() > (uint32_t)RK_EXT_RESERVED_BUFFERS) {
            (void)link_ble_send(TB_CHAR_POSE, buf, n);
        }
        break;
    }
    case PIPE_EV_TAP: {
        /* FW-12: a handle tap gesture. Lossy (no backlog): a tap only means something while the app is listening */
        tb_tap_event_t te = { .tap_id = s_tap_id++, .gesture = (tb_tap_gesture_t)ev->u.tap.count,
                              .side = (tb_tap_side_t)ev->u.tap.side };
        (void)sampling_task_uptime_ms_of(ev->u.tap.last_tap_index, &te.uptime_ms);
        uint8_t buf[TB_TAP_EVENT_MAX_SIZE];
        size_t n = 0;
        const bool sent = tb_tap_event_encode(&te, buf, sizeof buf, &n) == TB_OK &&
                          link_ble_send(TB_CHAR_SHOTS, buf, n) == LINK_BLE_SENT;
        ESP_LOGI("tap", "TAP x%u side %u%s", (unsigned)ev->u.tap.count, (unsigned)ev->u.tap.side,
                 sent ? "" : " (no app listening)");
        break;
    }
    case PIPE_EV_RESTART: break;
    }
}

static void on_command(const link_ble_cmd_t *c)
{
    cmd_result_t r;
    cmd_handle(&s_cmd, c->data, c->len, now_ms(), &r);
    uint8_t buf[TB_CRASH_LOG_MAX_SIZE > TB_COMMAND_RESPONSE_MAX_SIZE ? TB_CRASH_LOG_MAX_SIZE
                                                                     : TB_COMMAND_RESPONSE_MAX_SIZE];
    size_t n = 0;
    if (tb_command_response_encode(&r.resp, buf, sizeof buf, &n) == TB_OK) send_status_msg(buf, n);
    if (r.send_crash_log && tb_crash_log_encode(&r.crash_log, buf, sizeof buf, &n) == TB_OK) send_status_msg(buf, n);
    ESP_LOGI(TAG, "command 0x%02x seq %u -> %d", r.resp.command_id, r.resp.seq, (int)r.resp.result);
    if (r.config_changed) ESP_LOGI(TAG, "shot config stored (crc %08lx)", (unsigned long)s_cfg.config->crc);
    if (r.reboot) {
        /* a planned reboot loses nothing: spill every RAM record to flash first (as with no link), bounded */
        for (int i = 0; i < 2000 && backlog_stats(&s_backlog).ram > 0; i++) {
            backlog_service(&s_backlog, false, false);
            if (i % 8 == 7) vTaskDelay(pdMS_TO_TICKS(5)); /* let sampling drain the FIFO between flash writes */
        }
        ESP_LOGI(TAG, "reboot: %lu records still in RAM", (unsigned long)backlog_stats(&s_backlog).ram);
        vTaskDelay(pdMS_TO_TICKS(200)); /* let the response go out */
        esp_restart();
    }
}

static void link_main(void *arg)
{
    (void)arg;
    bool was_up = false;
    uint32_t last_status = 0;
    for (;;) {
        pipe_event_t ev;
        while (evq_receive(s_cfg.events, &ev, 0)) on_event(&ev);
        link_ble_cmd_t c;
        while (evq_receive(&s_cmdq, &c, 0)) on_command(&c);
        const bool up = link_ble_connected() && link_ble_subscribed(TB_CHAR_SHOTS);
        const uint32_t t = now_ms();
        if (up != was_up) {
            link_sm_connected(&s_link, up, t);
            was_up = up;
        }
        s_tx_budget = RK_LINK_PACKETS_PER_STEP;
        link_sm_poll(&s_link, t);
        if (s_cfg.ext != NULL) {
            const bool raw = s_cmd.mode == TB_MODE_RAW_DEBUG;
            if (!raw) link_ext_on_impact(&s_ext, s_cfg.ext); /* left raw mode: end the extension */
            const link_tx_t raw_tx = { tx_raw, NULL };
            (void)link_ext_pump(&s_ext, s_cfg.ext, &s_link, &raw_tx, raw, 2); /* after the shots: spare time only */
        }
        /* one step per loop: a sector erase stalls every task running from flash (cache off, up to ~45 ms). The
         * 5 ms between steps was not enough: back-to-back erases (36 after acking a spilled backlog) left
         * sampling, which catches up at most 32 samples per drain, falling behind until the FIFO overran
         * (bench 2026-11-12: 224 gap samples, last loss 37 ms after the last erase). Erases are now spaced
         * ERASE_GAP_MS apart so the FIFO empties between them; page writes are not paced. */
        const uint32_t erases = storage_esp_erase_stats().count;
        const bool may_erase = t - s_last_erase_ms >= ERASE_GAP_MS;
        backlog_service(&s_backlog, !s_link.in_flight && may_erase, up);
        if (storage_esp_erase_stats().count != erases) s_last_erase_ms = t;
        snapshot();
        if (t - last_status >= STATUS_EVERY_MS && link_ble_subscribed(TB_CHAR_STATUS)) {
            uint8_t buf[TB_STATUS_MAX_SIZE];
            const size_t n = read_status(buf, sizeof buf);
            if (n > 0) (void)link_ble_send(TB_CHAR_STATUS, buf, n);
            last_status = t;
        }
        vTaskDelay(pdMS_TO_TICKS(PERIOD_MS));
    }
}

bool link_task_start(const link_task_cfg_t *cfg, unsigned priority)
{
    s_cfg = *cfg;
    const bool have_flash = storage_esp_init(&s_flash, "backlog");
    const int st = backlog_init(&s_backlog, have_flash ? &s_flash : NULL);
    const backlog_stats_t bl = backlog_stats(&s_backlog);
    ESP_LOGI(TAG, "backlog %d: %lu shots waiting in flash (%lu slots, %lu torn, %lu crc errors)", st,
             (unsigned long)bl.flash, (unsigned long)bl.flash_slots, (unsigned long)bl.torn,
             (unsigned long)bl.crc_errors);
    link_ext_init(&s_ext, &cfg->scales);
    ESP_LOGI(TAG, "free heap %lu bytes (minimum so far %lu) before BLE starts", (unsigned long)esp_get_free_heap_size(),
             (unsigned long)esp_get_minimum_free_heap_size());
    const link_tx_t tx = { tx_shots, NULL };
    link_sm_init(&s_link, &s_backlog, &tx);
    s_cmd = (cmd_ctx_t){ .link = &s_link, .config = cfg->config, .kv = cfg->kv, .clock = &s_clock,
                         .mode = TB_MODE_PRODUCTION };
    evq_init(&s_cmdq, s_cmd_store, sizeof s_cmd_store[0], 4);
    snapshot();
    const link_ble_cfg_t ble = { .cmd_out = &s_cmdq, .read_status = read_status };
    if (!link_ble_start(&ble)) {
        ESP_LOGE(TAG, "BLE start failed");
        return false;
    }
    ESP_LOGI(TAG, "free heap %lu bytes (minimum so far %lu) with BLE started", (unsigned long)esp_get_free_heap_size(),
             (unsigned long)esp_get_minimum_free_heap_size());
    return xTaskCreateStatic(link_main, "link", sizeof s_stack / sizeof s_stack[0], NULL, priority, s_stack,
                             &s_tcb) != NULL;
}

uint32_t link_task_hits(void)
{
    taskENTER_CRITICAL(&s_mux);
    const uint32_t h = s_hits;
    taskEXIT_CRITICAL(&s_mux);
    return h;
}
