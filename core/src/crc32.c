#include "rk/crc32.h"

/* Bitwise, no table: 8 KB backlog records are written page by page, so speed is not the limit and a table would
 * cost 1 KB of const data on the racket. */
uint32_t rk_crc32_update(uint32_t crc, const void *data, size_t n)
{
    const uint8_t *p = data;
    crc = ~crc;
    for (size_t i = 0; i < n; i++) {
        crc ^= p[i];
        for (int k = 0; k < 8; k++) {
            crc = (crc >> 1) ^ (0xEDB88320u & (0u - (crc & 1u)));
        }
    }
    return ~crc;
}

uint32_t rk_crc32(const void *data, size_t n)
{
    return rk_crc32_update(0, data, n);
}
