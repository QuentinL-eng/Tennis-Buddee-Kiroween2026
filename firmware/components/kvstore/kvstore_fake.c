#include "kvstore_fake.h"

#include <string.h>

static kv_fake_entry_t *find(kv_fake_t *f, const char *key)
{
    for (int i = 0; i < KV_FAKE_KEYS; i++) {
        if (f->e[i].used && strcmp(f->e[i].key, key) == 0) return &f->e[i];
    }
    return NULL;
}

static int fake_get(void *ctx, const char *key, void *buf, size_t *len)
{
    kv_fake_entry_t *e = find(ctx, key);
    if (e == NULL) return KV_NOT_FOUND;
    if (e->len > *len) return KV_TOO_BIG;
    memcpy(buf, e->data, e->len);
    *len = e->len;
    return KV_OK;
}

static int fake_set(void *ctx, const char *key, const void *buf, size_t len)
{
    kv_fake_t *f = ctx;
    if (f->fail_writes || len > KV_FAKE_BLOB || strlen(key) >= sizeof f->e[0].key) return KV_ERR;
    kv_fake_entry_t *e = find(f, key);
    for (int i = 0; e == NULL && i < KV_FAKE_KEYS; i++) {
        if (!f->e[i].used) e = &f->e[i];
    }
    if (e == NULL) return KV_ERR;
    e->used = 1;
    strcpy(e->key, key);
    memcpy(e->data, buf, len);
    e->len = len;
    return KV_OK;
}

void kv_fake_init(kv_fake_t *f)
{
    memset(f, 0, sizeof *f);
    f->kv = (kvstore_t){ fake_get, fake_set, f };
}
