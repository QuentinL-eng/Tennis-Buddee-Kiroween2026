/* In-memory kvstore for host tests. A "reboot" is simply re-reading the same fake. */
#ifndef KVSTORE_FAKE_H
#define KVSTORE_FAKE_H

#include <stdint.h>

#include "kvstore.h"

#define KV_FAKE_KEYS 8
#define KV_FAKE_BLOB 256

typedef struct {
    char key[16];
    size_t len;
    uint8_t data[KV_FAKE_BLOB];
    int used;
} kv_fake_entry_t;

typedef struct {
    kv_fake_entry_t e[KV_FAKE_KEYS];
    int fail_writes; /* when non-zero, set() fails (a broken NVS) */
    kvstore_t kv;
} kv_fake_t;

void kv_fake_init(kv_fake_t *f);

#endif /* KVSTORE_FAKE_H */
