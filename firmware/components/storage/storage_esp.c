#include "storage_esp.h"

#include "esp_partition.h"

#define ESP_FLASH_PAGE 256u

static int esp_read(void *ctx, uint32_t off, void *buf, size_t n)
{
    return esp_partition_read(ctx, off, buf, n) == ESP_OK ? STORAGE_OK : STORAGE_ERR_IO;
}

static int esp_write(void *ctx, uint32_t off, const void *buf, size_t n)
{
    return esp_partition_write(ctx, off, buf, n) == ESP_OK ? STORAGE_OK : STORAGE_ERR_IO;
}

static int esp_erase(void *ctx, uint32_t off)
{
    const esp_partition_t *p = ctx;
    return esp_partition_erase_range(p, off, p->erase_size) == ESP_OK ? STORAGE_OK : STORAGE_ERR_IO;
}

static const storage_ops_t ESP_OPS = { esp_read, esp_write, esp_erase };

bool storage_esp_init(storage_t *s, const char *label)
{
    const esp_partition_t *p = esp_partition_find_first(ESP_PARTITION_TYPE_DATA, ESP_PARTITION_SUBTYPE_ANY, label);
    if (p == NULL) return false;
    *s = (storage_t){ &ESP_OPS, (void *)p, (uint32_t)p->size, (uint32_t)p->erase_size, ESP_FLASH_PAGE };
    return true;
}
