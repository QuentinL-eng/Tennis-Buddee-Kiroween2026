#include "kvstore_nvs.h"

#include "nvs.h"
#include "nvs_flash.h"

static int nvs_get(void *ctx, const char *key, void *buf, size_t *len)
{
    kv_nvs_t *s = ctx;
    esp_err_t err = nvs_get_blob((nvs_handle_t)s->handle, key, buf, len);
    if (err == ESP_ERR_NVS_NOT_FOUND) return KV_NOT_FOUND;
    if (err == ESP_ERR_NVS_INVALID_LENGTH) return KV_TOO_BIG;
    return err == ESP_OK ? KV_OK : KV_ERR;
}

static int nvs_set(void *ctx, const char *key, const void *buf, size_t len)
{
    kv_nvs_t *s = ctx;
    nvs_handle_t h = (nvs_handle_t)s->handle;
    if (nvs_set_blob(h, key, buf, len) != ESP_OK) return KV_ERR;
    return nvs_commit(h) == ESP_OK ? KV_OK : KV_ERR;
}

bool kv_nvs_open(kv_nvs_t *s, const char *ns)
{
    esp_err_t err = nvs_flash_init();
    if (err == ESP_ERR_NVS_NO_FREE_PAGES || err == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        if (nvs_flash_erase() != ESP_OK) return false; /* NVS layout from another firmware: start clean */
        err = nvs_flash_init();
    }
    if (err != ESP_OK) return false;
    nvs_handle_t h;
    if (nvs_open(ns, NVS_READWRITE, &h) != ESP_OK) return false;
    s->handle = (uint32_t)h;
    s->kv = (kvstore_t){ nvs_get, nvs_set, s };
    return true;
}
