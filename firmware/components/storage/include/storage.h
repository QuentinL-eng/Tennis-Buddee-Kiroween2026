/* Flash storage interface (FW-24): backlog and config reach flash only through this.
 * Semantics are NOR flash: erase sets a whole sector to 0xFF; a write can only clear bits (1 -> 0) and must stay
 * inside one page. Device: an ESP-IDF partition (storage_esp.c). Host: a strict fake (storage_fake.h). */
#ifndef STORAGE_H
#define STORAGE_H

#include <stddef.h>
#include <stdint.h>

typedef enum {
    STORAGE_OK = 0,
    STORAGE_ERR_RANGE = -1,      /* outside the storage */
    STORAGE_ERR_ALIGN = -2,      /* erase not sector-aligned, or a write crossing a page boundary */
    STORAGE_ERR_NOT_ERASED = -3, /* write would set a 0 bit back to 1 (fake only; real flash corrupts silently) */
    STORAGE_ERR_IO = -4          /* the device failed (or the fake's power was cut) */
} storage_status_t;

typedef struct {
    int (*read)(void *ctx, uint32_t off, void *buf, size_t n);
    int (*write)(void *ctx, uint32_t off, const void *buf, size_t n);
    int (*erase_sector)(void *ctx, uint32_t off);
} storage_ops_t;

typedef struct {
    const storage_ops_t *ops;
    void *ctx;
    uint32_t size;
    uint32_t sector_size;
    uint32_t page_size;
} storage_t;

/* Checked wrappers: bounds and alignment are enforced here for every backend. */
int storage_read(const storage_t *s, uint32_t off, void *buf, size_t n);
int storage_write(const storage_t *s, uint32_t off, const void *buf, size_t n);
int storage_erase_sector(const storage_t *s, uint32_t off);

#endif /* STORAGE_H */
