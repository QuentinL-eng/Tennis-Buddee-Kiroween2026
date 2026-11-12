/* Sampling task (ESP-IDF). See sampling_task.h; the logic it drives is sampling.c (host-tested). */
#include "sampling_task.h"

#include "esp_log.h"
#include "esp_task_wdt.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"
#include "rk/config.h"

#define CHECK_CONFIG_EVERY_MS 1000u

_Static_assert(configTICK_RATE_HZ == 1000, "the drain period is in ms ticks: set CONFIG_FREERTOS_HZ=1000");

static const char *TAG = "sampling";
static lsm_t *s_imu;
static sampling_t s_sampling;
static lsm_fifo_word_t s_words[RK_SAMPLING_MAX_WORDS];
static portMUX_TYPE s_mux = portMUX_INITIALIZER_UNLOCKED;
static int64_t s_anchor_us = -1; /* esp_timer time of the newest sample s_anchor_index; guarded by s_mux */
static uint32_t s_anchor_index;
static StaticTask_t s_tcb;
static StackType_t s_stack[3072 / sizeof(StackType_t)];

static void (*s_excl_fn)(lsm_t *imu, void *ctx); /* guarded by s_mux */
static void *s_excl_ctx;
static StaticSemaphore_t s_done_buf;
static SemaphoreHandle_t s_done;

static bool run_exclusive_if_asked(void)
{
    taskENTER_CRITICAL(&s_mux);
    void (*fn)(lsm_t *, void *) = s_excl_fn;
    void *ctx = s_excl_ctx;
    s_excl_fn = NULL;
    taskEXIT_CRITICAL(&s_mux);
    if (fn == NULL) return false;
    esp_task_wdt_delete(NULL); /* a bench routine may take seconds */
    fn(s_imu, ctx);
    const imu_bus_t bus = s_imu->bus;
    if (lsm_init(s_imu, &bus) != LSM_OK) ESP_LOGE(TAG, "IMU re-init after exclusive run failed");
    esp_task_wdt_add(NULL);
    xSemaphoreGive(s_done);
    return true;
}

bool sampling_task_run_exclusive(void (*fn)(lsm_t *imu, void *ctx), void *ctx)
{
    if (s_imu == NULL || fn == NULL) return false;
    taskENTER_CRITICAL(&s_mux);
    const bool busy = s_excl_fn != NULL;
    if (!busy) {
        s_excl_fn = fn;
        s_excl_ctx = ctx;
    }
    taskEXIT_CRITICAL(&s_mux);
    return !busy && xSemaphoreTake(s_done, portMAX_DELAY) == pdTRUE;
}

static void sampling_main(void *arg)
{
    (void)arg;
    uint32_t since_check_ms = 0;
    ESP_ERROR_CHECK(esp_task_wdt_add(NULL)); /* FW-26: a stalled sampling task panics and leaves a crash record */
    TickType_t wake = xTaskGetTickCount();
    for (;;) {
        vTaskDelayUntil(&wake, pdMS_TO_TICKS(RK_SAMPLING_DRAIN_MS));
        esp_task_wdt_reset();
        if (run_exclusive_if_asked()) wake = xTaskGetTickCount(); /* do not "catch up" on the missed periods */
        size_t n = 0;
        bool overrun = false;
        const int64_t t0 = esp_timer_get_time();
        const lsm_status_t st = lsm_fifo_read(s_imu, s_words, RK_SAMPLING_MAX_WORDS, &n, &overrun);
        const int64_t t1 = esp_timer_get_time();
        if (st != LSM_OK) {
            ESP_LOGW(TAG, "FIFO read failed (%d)", (int)st);
            continue;
        }
        taskENTER_CRITICAL(&s_mux);
        /* the clock is anchored to the sample counter at every read, so IMU and MCU oscillator drift never add up */
        const bool first_read = s_anchor_us < 0; /* drains what piled up since lsm_init: not a streaming latency */
        const uint32_t now_index =
            s_anchor_us < 0 ? 0u : s_anchor_index + (uint32_t)((t1 - s_anchor_us) * RK_SAMPLE_RATE_HZ / 1000000);
        sampling_feed(&s_sampling, s_words, n, overrun, now_index);
        if (sampling_next_index(&s_sampling) > 0u) {
            s_anchor_us = t1; /* the newest sample in the FIFO is about one sample old at the end of the read */
            s_anchor_index = sampling_next_index(&s_sampling) - 1u;
        }
        const uint32_t read_us = (uint32_t)(t1 - t0);
        if (!first_read && read_us > s_sampling.stats.worst_read_us) s_sampling.stats.worst_read_us = read_us;
        taskEXIT_CRITICAL(&s_mux);

        since_check_ms += RK_SAMPLING_DRAIN_MS;
        if (since_check_ms >= CHECK_CONFIG_EVERY_MS) { /* FW-5: settings lost (brown-out, ESD) -> re-init */
            since_check_ms = 0;
            const uint32_t before = s_imu->reinit_count;
            if (lsm_recover_if_needed(s_imu) != LSM_OK) ESP_LOGE(TAG, "IMU recovery failed");
            if (s_imu->reinit_count != before) ESP_LOGW(TAG, "IMU lost its settings; re-initialised");
        }
    }
}

bool sampling_task_start(lsm_t *imu, ringbuf_t *ring, unsigned priority)
{
    if (imu == NULL || ring == NULL || !imu->streaming || s_imu != NULL) return false;
    s_done = xSemaphoreCreateBinaryStatic(&s_done_buf);
    s_imu = imu;
    sampling_init(&s_sampling, ring, &imu->scales);
    return xTaskCreateStatic(sampling_main, "sampling", sizeof s_stack / sizeof s_stack[0], NULL, priority,
                             s_stack, &s_tcb) != NULL;
}

bool sampling_task_index_at(int64_t us, uint32_t *index)
{
    taskENTER_CRITICAL(&s_mux);
    const int64_t at = s_anchor_us;
    const uint32_t base = s_anchor_index;
    taskEXIT_CRITICAL(&s_mux);
    if (at < 0) return false;
    /* signed offset: the mic event is usually a few ms older than the latest anchor */
    const int64_t d = (us - at) * RK_SAMPLE_RATE_HZ / 1000000;
    if (d < 0 && (uint64_t)(-d) > base) return false;
    *index = (uint32_t)((int64_t)base + d);
    return true;
}

bool sampling_task_uptime_ms_of(uint32_t index, uint32_t *uptime_ms)
{
    taskENTER_CRITICAL(&s_mux);
    const int64_t at = s_anchor_us;
    const uint32_t base = s_anchor_index;
    taskEXIT_CRITICAL(&s_mux);
    if (at < 0) return false;
    const int64_t d_samples = (int64_t)(int32_t)(index - base); /* indices wrap; a shot is near "now" */
    *uptime_ms = (uint32_t)((at + d_samples * 1000000 / RK_SAMPLE_RATE_HZ) / 1000);
    return true;
}

sampling_stats_t sampling_task_stats(void)
{
    taskENTER_CRITICAL(&s_mux);
    const sampling_stats_t s = s_sampling.stats;
    taskEXIT_CRITICAL(&s_mux);
    return s;
}
