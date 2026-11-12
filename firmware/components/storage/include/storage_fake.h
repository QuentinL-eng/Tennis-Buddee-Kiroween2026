/* Strict fake NOR flash for host tests (FW-24). Stricter than real flash: setting a 0 bit back to 1 without an erase
 * is an error instead of silent corruption. Counts erases per sector, and can cut power mid-write for recovery tests.
 * Host builds only. */
#ifndef STORAGE_FAKE_H
#define STORAGE_FAKE_H

#include <stdbool.h>

#include "storage.h"

#define FAKE_FLASH_MAX_SECTORS 512

typedef struct {
    uint8_t *mem;
    uint32_t erase_count[FAKE_FLASH_MAX_SECTORS];
    uint32_t writes;          /* successful write calls */
    bool power_cut_armed;
    uint32_t bytes_until_cut; /* bytes that still reach the flash before power dies */
    bool powered;
    storage_t storage;
} fake_flash_t;

/* mem must hold `size` bytes; it is erased to 0xFF. size must be a multiple of sector_size. */
bool fake_flash_init(fake_flash_t *f, uint8_t *mem, uint32_t size, uint32_t sector_size, uint32_t page_size);

/* After `bytes` more bytes are programmed, power dies: the rest of that write and every later write or erase fail
 * with STORAGE_ERR_IO and leave the flash as it was at the cut. Reads keep working (inspection after "reboot"). */
void fake_flash_cut_power_after(fake_flash_t *f, uint32_t bytes);

/* "Reboot": power back on, contents kept. */
void fake_flash_power_on(fake_flash_t *f);

#endif /* STORAGE_FAKE_H */
