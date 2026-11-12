/* CRC-32 (IEEE 802.3, reflected, poly 0xEDB88320, init and xorout 0xFFFFFFFF). One implementation for the racket's
 * backlog and config records and for the app, which must compute the same config_crc (protocol SetShotConfig). */
#ifndef RK_CRC32_H
#define RK_CRC32_H

#include <stddef.h>
#include <stdint.h>

/* CRC of a whole buffer. */
uint32_t rk_crc32(const void *data, size_t n);

/* Incremental form: crc = rk_crc32_update(0, part1, n1); crc = rk_crc32_update(crc, part2, n2); ...
 * gives the same result as rk_crc32 over the concatenation. */
uint32_t rk_crc32_update(uint32_t crc, const void *data, size_t n);

#endif /* RK_CRC32_H */
