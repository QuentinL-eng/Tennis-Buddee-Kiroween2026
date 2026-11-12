#include "storage_fake.h"

#include <string.h>

static int fake_read(void *ctx, uint32_t off, void *buf, size_t n)
{
    fake_flash_t *f = ctx;
    memcpy(buf, f->mem + off, n);
    return STORAGE_OK;
}

static int fake_write(void *ctx, uint32_t off, const void *buf, size_t n)
{
    fake_flash_t *f = ctx;
    const uint8_t *src = buf;
    if (!f->powered) return STORAGE_ERR_IO;
    for (size_t i = 0; i < n; i++) {
        if ((uint8_t)(src[i] & (uint8_t)~f->mem[off + i]) != 0) return STORAGE_ERR_NOT_ERASED;
    }
    for (size_t i = 0; i < n; i++) {
        if (f->power_cut_armed) {
            if (f->bytes_until_cut == 0) {
                f->powered = false;
                return STORAGE_ERR_IO;
            }
            f->bytes_until_cut--;
        }
        f->mem[off + i] &= src[i];
    }
    f->writes++;
    return STORAGE_OK;
}

static int fake_erase(void *ctx, uint32_t off)
{
    fake_flash_t *f = ctx;
    if (!f->powered) return STORAGE_ERR_IO;
    memset(f->mem + off, 0xFF, f->storage.sector_size);
    f->erase_count[off / f->storage.sector_size]++;
    return STORAGE_OK;
}

static const storage_ops_t FAKE_OPS = { fake_read, fake_write, fake_erase };

bool fake_flash_init(fake_flash_t *f, uint8_t *mem, uint32_t size, uint32_t sector_size, uint32_t page_size)
{
    if (f == NULL || mem == NULL || sector_size == 0 || page_size == 0 || size % sector_size != 0 ||
        sector_size % page_size != 0 || size / sector_size > FAKE_FLASH_MAX_SECTORS) {
        return false;
    }
    memset(f, 0, sizeof *f);
    memset(mem, 0xFF, size);
    f->mem = mem;
    f->powered = true;
    f->storage = (storage_t){ &FAKE_OPS, f, size, sector_size, page_size };
    return true;
}

void fake_flash_cut_power_after(fake_flash_t *f, uint32_t bytes)
{
    f->power_cut_armed = true;
    f->bytes_until_cut = bytes;
}

void fake_flash_power_on(fake_flash_t *f)
{
    f->powered = true;
    f->power_cut_armed = false;
}
