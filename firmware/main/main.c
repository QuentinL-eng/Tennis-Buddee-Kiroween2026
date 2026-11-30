/* Racket firmware entry point: wiring only (firmware design, < 100 lines). Modules are added as their tasks land.
 * Phase 1 bench stage: crash log -> IMU (range readback) -> sampling -> pipeline (+ mic) -> hits on the serial
 * console, plus the diag console ("help"). BLE link and backlog delivery arrive with tasks 17 and 18. */
#include <string.h>

#include "audio_task.h"
#include "console.h"
#include "extension.h"
#include "fwconfig.h"
#include "link_task.h"
#include "crashlog_esp.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "fw_version.h"
#include "kvstore_nvs.h"
#include "lsm6dsv320x_esp.h"
#include "pipeline_task.h"
#include "rk/config.h"
#include "rk/version.h"
#include "sampling_task.h"
#include "tb_proto/tb_proto.h"

/* priorities: firmware/docs/tasks.md (task 22) */
#define PRIO_SAMPLING 24
#define PRIO_PIPELINE 20
#define PRIO_LINK 15
#define PRIO_AUDIO 10
#define PRIO_CONSOLE 2
#define RING_SAMPLES 512u /* 0.5 s of slack between sampling and pipeline */

static const char *TAG = "racket";

static ringbuf_t ring;
static ring_sample_t ring_store[RING_SAMPLES];
static evq_t outq, freeq, micq;
static pipe_event_t out_store[64];
static uint8_t free_store[PIPE_WINDOW_SLOTS];
static uint32_t mic_store[8];
static pipe_window_t windows[PIPE_WINDOW_SLOTS];
static lsm_t imu;
static kv_nvs_t kv;
static fwconfig_t shot_cfg;
static ext_slot_t ext_slots[RK_EXT_STORE_SAMPLES]; /* raw sample store for the raw_debug extension: 24 B per sample; 2048 left BLE without memory (config.h) */
static ext_store_t ext_store;

void app_main(void)
{
    ESP_LOGI(TAG, "firmware %d.%d.%d, protocol %d.%d, core 0x%06lx", FW_VERSION_MAJOR, FW_VERSION_MINOR,
             FW_VERSION_PATCH, TB_PROTO_MAJOR, TB_PROTO_MINOR, (unsigned long)rk_core_version());
    crash_boot_t boot = { 0 };
    if (!kv_nvs_open(&kv, "racket") || crashlog_esp_boot(&kv.kv, &boot) != KV_OK) ESP_LOGE(TAG, "NVS unavailable");

    imu_bus_t bus;
    lsm_status_t st = LSM_ERR_BUS;
    const bool bus_ok = lsm_esp_bus_init(&bus);
    for (int attempt = 0; bus_ok && attempt < 5; attempt++) { /* a reset mid-transfer can upset the IMU */
        st = lsm_init(&imu, &bus);
        if (st == LSM_OK) break;
        ESP_LOGW(TAG, "imu init attempt %d: %d", attempt + 1, (int)st);
        vTaskDelay(pdMS_TO_TICKS(50));
    }
    ESP_LOGI(TAG, "imu init %d (0 ok; readback mismatch at reg 0x%02x)", (int)st, imu.mismatch_reg);
    if (st == LSM_OK) { /* FW-1: never stream with an unverified range */
        ringbuf_init(&ring, ring_store, sizeof ring_store[0], RING_SAMPLES);
        evq_init(&outq, out_store, sizeof out_store[0], 64);
        evq_init(&freeq, free_store, sizeof free_store[0], PIPE_WINDOW_SLOTS);
        evq_init(&micq, mic_store, sizeof mic_store[0], 8);
        ESP_LOGI(TAG, "shot config: %s (crc %08lx)",
                 fwconfig_load(&shot_cfg, &kv.kv) == FWCONFIG_FROM_STORE ? "stored" : "defaults",
                 (unsigned long)shot_cfg.crc);
        const bool have_ext = ext_store_init(&ext_store, ext_slots, RK_EXT_STORE_SAMPLES);
        if (!have_ext) ESP_LOGE(TAG, "extension store init failed: raw_debug will send nothing");
        pipe_cfg_t cfg = { .in = &ring, .out = &outq, .free_slots = &freeq, .mic_in = &micq, .windows = windows,
                           .scales = imu.scales, .pose_every = 33 /* ~30 Hz pose stream (FW-14) */ };
        memcpy(cfg.matrix, shot_cfg.matrix, sizeof cfg.matrix);
        /* the shot analysis profile comes from the stored shot config (defaults until the app sends one) */
        rk_shot_profile_default(&cfg.profile);
        cfg.profile.effective_radius_m = tb_set_shot_config_swing_radius_si(&shot_cfg.msg);
        cfg.profile.right_handed = shot_cfg.msg.handedness == TB_HANDEDNESS_RIGHT;
        if (!pipeline_task_start(&cfg, PRIO_PIPELINE)) ESP_LOGE(TAG, "pipeline start failed");
        const link_task_cfg_t lc = { .events = &outq, .free_slots = &freeq, .windows = windows, .scales = imu.scales,
                                     .kv = &kv.kv, .config = &shot_cfg, .boot = boot, .imu = &imu,
                                     .ext = have_ext ? &ext_store : NULL };
        if (!link_task_start(&lc, PRIO_LINK)) ESP_LOGE(TAG, "link start failed");
        if (!sampling_task_start(&imu, &ring, have_ext ? &ext_store : NULL, PRIO_SAMPLING)) ESP_LOGE(TAG, "sampling start failed");
        if (!audio_task_start(&micq, sampling_task_index_at, PRIO_AUDIO)) ESP_LOGW(TAG, "mic start failed");
    }
    if (!console_start(&kv.kv, &boot, PRIO_CONSOLE)) ESP_LOGE(TAG, "console start failed");
    for (;;) { /* about once a second: the uptime a crash record will carry */
        crashlog_esp_tick();
        vTaskDelay(pdMS_TO_TICKS(1000));
    }
}
