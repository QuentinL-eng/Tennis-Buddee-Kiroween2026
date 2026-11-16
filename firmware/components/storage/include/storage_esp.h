/* Device backend of storage.h: one ESP-IDF data partition, found by label (partition table: firmware task 21). */
#ifndef STORAGE_ESP_H
#define STORAGE_ESP_H

#include <stdbool.h>

#include "storage.h"

/* Bind *s to the partition named `label`. False if the partition table has no such partition. */
bool storage_esp_init(storage_t *s, const char *label);

/* Diag: erases done so far, the uptime (ms) the last one started, and the longest one (us). */
typedef struct {
    uint32_t count;
    uint32_t last_ms;
    uint32_t worst_us;
} storage_esp_erase_stats_t;
storage_esp_erase_stats_t storage_esp_erase_stats(void);

#endif /* STORAGE_ESP_H */
