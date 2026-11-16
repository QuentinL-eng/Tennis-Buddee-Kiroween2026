#include "storage_esp.h"

#include "esp_partition.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"

#define ESP_FLASH_PAGE 256u

static int esp_read(void *ctx, uint32_t off, void *buf, size_t n)
{
    return esp_partition_read(ctx, off, buf, n) == ESP_OK ? STORAGE_OK : STORAGE_ERR_IO;
}

static int esp_write(void *ctx, uint32_t off, const void *buf, size_t n)
{
    return esp_partition_write(ctx, off, buf, n) == ESP_OK ? STORAGE_OK : STORAGE_ERR_IO;
}

static storage_esp_erase_stats_t s_erase; /* guarded by s_mux: written by the backlog's task, read by diag */
static portMUX_TYPE s_mux = portMUX_INITIALIZER_UNLOCKED;

static int esp_erase(void *ctx, uint32_t off)
{
    const esp_partition_t *p = ctx;
    const int64_t t0 = esp_timer_get_time();
    const esp_err_t err = esp_partition_erase_range(p, off, p->erase_size);
    const uint32_t took = (uint32_t)(esp_timer_get_time() - t0);
    taskENTER_CRITICAL(&s_mux);
    s_erase.count++;
    s_erase.last_ms = (uint32_t)(t0 / 1000);
    if (took > s_erase.worst_us) s_erase.worst_us = took;
    taskEXIT_CRITICAL(&s_mux);
    return err == ESP_OK ? STORAGE_OK : STORAGE_ERR_IO;
}

storage_esp_erase_stats_t storage_esp_erase_stats(void)
{
    taskENTER_CRITICAL(&s_mux);
    const storage_esp_erase_stats_t e = s_erase;
    taskEXIT_CRITICAL(&s_mux);
    return e;
}

static const storage_ops_t ESP_OPS = { esp_read, esp_write, esp_erase };

bool storage_esp_init(storage_t *s, const char *label)
{
    const esp_partition_t *p = esp_partition_find_first(ESP_PARTITION_TYPE_DATA, ESP_PARTITION_SUBTYPE_ANY, label);
    if (p == NULL) return false;
    *s = (storage_t){ &ESP_OPS, (void *)p, (uint32_t)p->size, (uint32_t)p->erase_size, ESP_FLASH_PAGE };
    return true;
}
