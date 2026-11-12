/* Pipeline task. See pipeline_task.h. Its events go to the link task through the pipeline's output queue. */
#include "pipeline_task.h"

#include "esp_log.h"
#include "esp_task_wdt.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#define STEP_SAMPLES 64u
#define PERIOD_MS 2u

static pipe_t s_pipe;
static portMUX_TYPE s_mux = portMUX_INITIALIZER_UNLOCKED;
static pipe_stats_t s_stats;
static uint32_t s_worst_us;
static StaticTask_t s_tcb;
static StackType_t s_stack[4096 / sizeof(StackType_t)];

static void pipeline_main(void *arg)
{
    (void)arg;
    ESP_ERROR_CHECK(esp_task_wdt_add(NULL)); /* FW-26 */
    for (;;) {
        esp_task_wdt_reset();
        uint32_t n;
        do {
            const int64_t t0 = esp_timer_get_time();
            n = pipe_step(&s_pipe, STEP_SAMPLES);
            const uint32_t us = (uint32_t)(esp_timer_get_time() - t0);
            taskENTER_CRITICAL(&s_mux);
            if (n > 0 && us > s_worst_us) s_worst_us = us;
            s_stats = pipe_stats(&s_pipe);
            taskEXIT_CRITICAL(&s_mux);
        } while (n == STEP_SAMPLES);
        vTaskDelay(pdMS_TO_TICKS(PERIOD_MS));
    }
}

bool pipeline_task_start(const pipe_cfg_t *cfg, unsigned priority)
{
    if (!pipe_init(&s_pipe, cfg)) return false;
    return xTaskCreateStatic(pipeline_main, "pipeline", sizeof s_stack / sizeof s_stack[0], NULL, priority,
                             s_stack, &s_tcb) != NULL;
}

pipe_stats_t pipeline_task_stats(void)
{
    taskENTER_CRITICAL(&s_mux);
    const pipe_stats_t s = s_stats;
    taskEXIT_CRITICAL(&s_mux);
    return s;
}

uint32_t pipeline_task_worst_step_us(void)
{
    taskENTER_CRITICAL(&s_mux);
    const uint32_t w = s_worst_us;
    taskEXIT_CRITICAL(&s_mux);
    return w;
}
