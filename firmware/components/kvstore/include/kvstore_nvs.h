/* Device kvstore on ESP-IDF NVS, one namespace per store. */
#ifndef KVSTORE_NVS_H
#define KVSTORE_NVS_H

#include <stdbool.h>
#include <stdint.h>

#include "kvstore.h"

typedef struct {
    uint32_t handle; /* nvs_handle_t */
    kvstore_t kv;
} kv_nvs_t;

/* Opens (and on first boot creates) NVS namespace `ns`. Calls nvs_flash_init() if needed. */
bool kv_nvs_open(kv_nvs_t *s, const char *ns);

#endif /* KVSTORE_NVS_H */
