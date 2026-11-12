/* INMP441 pure helpers (host-tested). See inmp441.h. */
#include "inmp441.h"

#include <string.h>

#include "rk/config.h"

static uint32_t mag(int32_t x)
{
    return x < 0 ? (uint32_t)(-(int64_t)x) : (uint32_t)x;
}

uint32_t inmp_convert(int32_t *buf, size_t n)
{
    uint32_t clipped = 0;
    for (size_t i = 0; i < n; i++) {
        buf[i] = inmp_sample(buf[i]);
        if (mag(buf[i]) >= RK_MIC_CLIP_COUNTS) clipped++;
    }
    return clipped;
}

inmp_status_t inmp_check_format(const int32_t *slots, size_t n)
{
    if (slots == NULL || n < 64) return INMP_ERR_ARG;
    /* the data bits only: the floating low byte never counts */
    const int32_t first = inmp_sample(slots[0]);
    bool differ = false;
    int64_t sum = 0;
    for (size_t i = 0; i < n; i++) {
        const int32_t x = inmp_sample(slots[i]);
        differ |= x != first;
        sum += x;
    }
    if (!differ) return INMP_ERR_STUCK;
    /* swapped bytes with a quiet (0) low byte put that 0 on top: every sample lands in 0..65535. Real audio is
     * never confined there (centred, it goes negative; with this PCB's offset it is far outside) */
    size_t low16 = 0;
    for (size_t i = 0; i < n; i++) {
        const int32_t x = inmp_sample(slots[i]);
        low16 += x >= 0 && x <= 0xFFFF;
    }
    if (low16 == n) return INMP_ERR_BYTE_ORDER;
    /* Judge the signal around its mean: on this PCB the mic shows a large offset that drifts for seconds after
     * start-up (measured: -1.0e6 counts at 1 s, -0.5e6 at 2 s), so the offset itself says nothing about format. */
    const int64_t mean = sum / (int64_t)n;
    size_t loud = 0, tiny = 0;
    for (size_t i = 0; i < n; i++) {
        const int64_t ac = (int64_t)inmp_sample(slots[i]) - mean;
        const uint64_t m = ac < 0 ? (uint64_t)-ac : (uint64_t)ac;
        loud += m >= RK_MIC_QUIET_MAX_COUNTS;
        tiny += m < RK_MIC_NOISE_MIN_COUNTS;
    }
    /* swapped bytes put the floating low byte on top: the variation is near full scale */
    if (loud * 2 >= n) return INMP_ERR_BYTE_ORDER;
    /* never below the mic's own noise: data shifted down a byte varies by a few counts only */
    if (tiny * 2 >= n) return INMP_ERR_BYTE_ORDER;
    return INMP_OK;
}
