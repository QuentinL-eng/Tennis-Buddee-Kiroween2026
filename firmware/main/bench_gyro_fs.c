/* Bench experiment for ADR 0004 (does FS_G = 101 really give +-4000 dps?). Becomes the diag "gyro sweep" handler.
 * Alternates 8 s windows at FS_G 100 (+-2000, control) and 101 (+-4000 per datasheet). In each window it integrates
 * the gyro with the sensitivity that matches the code, and compares the rotation with the tilt the accelerometer
 * sees between the window's start and end. ratio = gyro angle / gravity angle: ~1 when the assumed scale is right,
 * ~2 if the chip stays at +-2000 while +-4000 is assumed. Needs a slow back-and-forth tilt by hand. */
#include "bench_gyro_fs.h"

#include <math.h>
#include <stdlib.h>

#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

static const char *TAG = "gyro_fs";

#define WINDOW_US 8000000LL
#define PERIOD_MS 5 /* 200 Hz polling is enough for a hand tilt */
#define DEG(x) ((double)(x) * 57.29578)

static void accel_dir(lsm_t *imu, float v[3])
{
    /* low-g accel is unaffected by FS_G; read it through the normal path's registers */
    uint8_t a[6];
    imu->bus.read(imu->bus.ctx, LSM_REG_OUTX_L_A, a, 6);
    for (int i = 0; i < 3; i++) v[i] = (float)(int16_t)(uint16_t)(a[2 * i] | (a[2 * i + 1] << 8));
    float n = sqrtf(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    for (int i = 0; i < 3; i++) v[i] /= n;
}

static void window(lsm_t *imu, uint8_t code, float mdps_per_lsb)
{
    uint8_t rb = 0;
    lsm_status_t st = lsm_bench_set_gyro_fs(imu, code, &rb);
    float start[3], end[3];
    accel_dir(imu, start);
    double angle = 0;
    int64_t t0 = esp_timer_get_time(), last = t0;
    int32_t peak = 0;
    while (esp_timer_get_time() - t0 < WINDOW_US) {
        vTaskDelay(pdMS_TO_TICKS(PERIOD_MS));
        int16_t g[3];
        if (lsm_bench_read_gyro_raw(imu, g) != LSM_OK) continue;
        int64_t now = esp_timer_get_time();
        double dt = (double)(now - last) * 1e-6;
        last = now;
        double w = 0; /* rad/s with the assumed sensitivity */
        for (int i = 0; i < 3; i++) {
            double r = (double)g[i] * (double)mdps_per_lsb * 1e-3 * 0.017453293;
            w += r * r;
            if (abs(g[i]) > peak) peak = abs(g[i]);
        }
        angle += sqrt(w) * dt;
    }
    accel_dir(imu, end);
    double c = (double)(start[0] * end[0] + start[1] * end[1] + start[2] * end[2]);
    if (c > 1) c = 1;
    if (c < -1) c = -1;
    double tilt = acos(c);
    ESP_LOGI(TAG, "code %u readback 0x%02x (%s) gyro %.1f deg  gravity %.1f deg  ratio %.2f  peak %ld counts",
             code, rb, st == LSM_OK ? "held" : "NOT held", DEG(angle), DEG(tilt), tilt > 0.05 ? angle / tilt : 0.0,
             (long)peak);
}

void bench_gyro_fs_run(lsm_t *imu, int rounds)
{
    ESP_LOGI(TAG, "tilt the racket slowly back and forth (about 90 deg), pausing at each end");
    for (int r = 0; r < rounds; r++) {
        window(imu, 4, 70.0f);  /* +-2000 dps: 70 mdps/LSB (control) */
        window(imu, 5, 140.0f); /* +-4000 dps per datasheet: 140 mdps/LSB */
    }
    ESP_LOGI(TAG, "done");
}
