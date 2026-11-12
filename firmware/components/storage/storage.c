#include "storage.h"

static int in_range(const storage_t *s, uint32_t off, size_t n)
{
    return n <= s->size && off <= s->size - (uint32_t)n;
}

int storage_read(const storage_t *s, uint32_t off, void *buf, size_t n)
{
    if (!in_range(s, off, n)) return STORAGE_ERR_RANGE;
    return n == 0 ? STORAGE_OK : s->ops->read(s->ctx, off, buf, n);
}

int storage_write(const storage_t *s, uint32_t off, const void *buf, size_t n)
{
    if (!in_range(s, off, n)) return STORAGE_ERR_RANGE;
    if (n == 0) return STORAGE_OK;
    if (off / s->page_size != (off + (uint32_t)n - 1u) / s->page_size) return STORAGE_ERR_ALIGN;
    return s->ops->write(s->ctx, off, buf, n);
}

int storage_erase_sector(const storage_t *s, uint32_t off)
{
    if (off % s->sector_size != 0) return STORAGE_ERR_ALIGN;
    if (!in_range(s, off, s->sector_size)) return STORAGE_ERR_RANGE;
    return s->ops->erase_sector(s->ctx, off);
}
