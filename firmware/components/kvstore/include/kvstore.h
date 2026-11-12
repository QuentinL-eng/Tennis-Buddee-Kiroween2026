/* Small key-value blob store for settings that must survive a reboot (shot config, crash log).
 * Device: ESP-IDF NVS (kvstore_nvs.c). Host: an in-memory fake that keeps its contents across a simulated reboot. */
#ifndef KVSTORE_H
#define KVSTORE_H

#include <stddef.h>

typedef enum {
    KV_OK = 0,
    KV_NOT_FOUND = -1,
    KV_TOO_BIG = -2, /* the stored blob does not fit the caller's buffer */
    KV_ERR = -3
} kv_status_t;

typedef struct {
    /* *len: in = buffer size, out = blob size */
    int (*get)(void *ctx, const char *key, void *buf, size_t *len);
    int (*set)(void *ctx, const char *key, const void *buf, size_t len);
    void *ctx;
} kvstore_t;

#endif /* KVSTORE_H */
