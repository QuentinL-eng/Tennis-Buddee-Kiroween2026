/* Audio task (ESP-IDF). See audio_task.h; the logic is audio.c and inmp441.c (host-tested). */
#include "audio_task.h"

#include "audio.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "rk/config.h"

#define BOOT_CHECK_SLOTS 1024u

static const char *TAG = "audio";
static evq_t *s_out;
static bool (*s_index_at)(int64_t us, uint32_t *index);
static audio_stats_t s_stats;
static mic_trig_t s_trig;
static mic_dc_t s_dc;
static int32_t s_buf[BOOT_CHECK_SLOTS];
static portMUX_TYPE s_mux = portMUX_INITIALIZER_UNLOCKED;
static StaticTask_t s_tcb;
static StackType_t s_stack[4096 / sizeof(StackType_t)];

/* Capture BOOT_CHECK_SLOTS after the mic's start-up and run the format check. */
static inmp_status_t capture_and_check(uint32_t rate_hz)
{
    size_t got = 0, total = 0;
    /* INMP441 start-up: zeros for up to ~85 ms after the clock starts, then a large offset that its DC-blocking
     * filter takes a while to remove; skip 1 s of it */
    for (uint32_t skipped = 0; skipped < rate_hz; skipped += (uint32_t)got) {
        if (inmp_read(s_buf, BOOT_CHECK_SLOTS, &got, 200) != INMP_OK || got == 0) break;
    }
    while (total < BOOT_CHECK_SLOTS) {
        if (inmp_read(s_buf + total, BOOT_CHECK_SLOTS - total, &got, 200) != INMP_OK || got == 0) break;
        total += got;
    }
    return total < BOOT_CHECK_SLOTS ? INMP_ERR_I2S : inmp_check_format(s_buf, total);
}

/* Diagnosis when the configured wiring reads nothing: try every assignment of the three mic pins, both slots
 * and three sample rates, and report which (if any) gives real audio. Bench aid only: the firmware keeps using
 * config.h, so a wrong config.h is fixed there, not papered over at run time. */
static void wiring_scan(void)
{
    static const int pins[3] = { RK_PIN_MIC_SCK, RK_PIN_MIC_WS, RK_PIN_MIC_SD };
    static const int perm[6][3] = { { 0, 1, 2 }, { 0, 2, 1 }, { 1, 0, 2 }, { 1, 2, 0 }, { 2, 0, 1 }, { 2, 1, 0 } };
    static const uint32_t rates[3] = { 16000, 32000, 48000 };
    inmp_stop();
    for (int r = 0; r < 3; r++) {
        for (int p = 0; p < 6; p++) {
            for (int right = 0; right < 2; right++) {
                const inmp_wiring_t w = { pins[perm[p][0]], pins[perm[p][1]], pins[perm[p][2]], right != 0, rates[r] };
                if (inmp_start_with(&w) != INMP_OK) continue;
                const inmp_status_t st = capture_and_check(w.rate_hz);
                int32_t mn = INT32_MAX, mx = INT32_MIN;
                for (size_t i = 0; i < BOOT_CHECK_SLOTS; i++) {
                    const int32_t x = inmp_sample(s_buf[i]);
                    if (x < mn) mn = x;
                    if (x > mx) mx = x;
                }
                ESP_LOGW(TAG, "scan sck=%d ws=%d sd=%d %s %lu Hz: check %d, range %ld..%ld", w.sck, w.ws, w.sd,
                         w.right ? "right" : "left", (unsigned long)w.rate_hz, (int)st, (long)mn, (long)mx);
                inmp_stop();
            }
        }
    }
    inmp_start(); /* back to the configured wiring */
}

static void boot_check(void)
{
    s_stats.format = capture_and_check(RK_MIC_RATE_HZ);
    {
        int32_t mn = INT32_MAX, mx = INT32_MIN;
        int64_t sum = 0;
        for (size_t i = 0; i < BOOT_CHECK_SLOTS; i++) {
            const int32_t x = inmp_sample(s_buf[i]);
            mn = x < mn ? x : mn;
            mx = x > mx ? x : mx;
            sum += x;
        }
        ESP_LOGI(TAG, "mic boot check %d: range %ld..%ld, mean %ld counts", (int)s_stats.format, (long)mn, (long)mx,
                 (long)(sum / (int64_t)BOOT_CHECK_SLOTS));
    }
    if (s_stats.format != INMP_OK) {
        ESP_LOGE(TAG, "mic check failed (%d); triggers off. first slots: %08lx %08lx %08lx %08lx",
                 (int)s_stats.format, (unsigned long)s_buf[0], (unsigned long)s_buf[1], (unsigned long)s_buf[2],
                 (unsigned long)s_buf[3]);
        wiring_scan();
    }
}

static void audio_main(void *arg)
{
    (void)arg;
    boot_check();
    mic_trig_init(&s_trig);
    for (;;) {
        size_t got = 0;
        if (inmp_read(s_buf, RK_MIC_FRAME_SAMPLES, &got, 100) != INMP_OK || got == 0) continue;
        /* the frame just finished: its last sample is "now" */
        const int64_t t0 = esp_timer_get_time() - (int64_t)(got - 1) * 1000000 / RK_MIC_RATE_HZ;
        const uint32_t clipped = inmp_convert(s_buf, got); /* clipping is judged on the raw samples */
        mic_dc_remove(&s_dc, s_buf, got);
        int64_t at_us;
        const bool trig = s_stats.format == INMP_OK && mic_trig_frame(&s_trig, s_buf, got, t0, &at_us);
        uint32_t index;
        bool lost = false;
        if (trig) lost = !s_index_at(at_us, &index) || !evq_send(s_out, &index, 0);
        taskENTER_CRITICAL(&s_mux);
        s_stats.frames++;
        s_stats.clipped += clipped;
        s_stats.triggers += trig;
        s_stats.lost += lost;
        taskEXIT_CRITICAL(&s_mux);
    }
}

bool audio_task_start(evq_t *mic_out, bool (*index_at)(int64_t us, uint32_t *index), unsigned priority)
{
    if (mic_out == NULL || index_at == NULL || s_out != NULL) return false;
    s_out = mic_out;
    s_index_at = index_at;
    s_stats.format = inmp_start();
    if (s_stats.format != INMP_OK) return false;
    return xTaskCreateStatic(audio_main, "audio", sizeof s_stack / sizeof s_stack[0], NULL, priority, s_stack,
                             &s_tcb) != NULL;
}

audio_stats_t audio_task_stats(void)
{
    taskENTER_CRITICAL(&s_mux);
    const audio_stats_t s = s_stats;
    taskEXIT_CRITICAL(&s_mux);
    return s;
}
