/* Firmware task 15: INMP441 sample format, clipping count and the boot byte-order check (FW-6). */
#include "unity.h"

#include "inmp441.h"
#include "rk/config.h"

void setUp(void) {}
void tearDown(void) {}

/* a 24-bit value as the mic puts it in a 32-bit slot, with `junk` in the floating low byte */
static int32_t slot(int32_t v24, uint8_t junk)
{
    return (int32_t)(((uint32_t)v24 << 8) | junk);
}

static void test_sample_drops_the_floating_low_byte_exactly(void)
{
    TEST_ASSERT_EQUAL_INT32(0, inmp_sample(slot(0, 0xFF)));
    TEST_ASSERT_EQUAL_INT32(-1, inmp_sample(slot(-1, 0x7F))); /* truncating division would give 0 */
    TEST_ASSERT_EQUAL_INT32(-1, inmp_sample(slot(-1, 0x00)));
    TEST_ASSERT_EQUAL_INT32(RK_MIC_FULL_SCALE, inmp_sample(slot(RK_MIC_FULL_SCALE, 0xAA)));
    TEST_ASSERT_EQUAL_INT32(-RK_MIC_FULL_SCALE - 1, inmp_sample(slot(-RK_MIC_FULL_SCALE - 1, 0x55)));
    TEST_ASSERT_EQUAL_INT32(12345, inmp_sample(slot(12345, 0x80)));
}

static void test_convert_counts_clipped_samples(void)
{
    int32_t b[6] = { slot(0, 1), slot(RK_MIC_FULL_SCALE, 0), slot(-RK_MIC_FULL_SCALE - 1, 9),
                     slot(RK_MIC_CLIP_COUNTS, 0), slot(RK_MIC_CLIP_COUNTS - 1, 0), slot(-RK_MIC_CLIP_COUNTS, 3) };
    TEST_ASSERT_EQUAL_UINT32(4, inmp_convert(b, 6));
    TEST_ASSERT_EQUAL_INT32(RK_MIC_FULL_SCALE, b[1]);
    TEST_ASSERT_EQUAL_INT32(-RK_MIC_CLIP_COUNTS, b[5]);
}

static int32_t quiet[256];

static void fill_quiet(void)
{
    uint32_t r = 12345;
    for (int i = 0; i < 256; i++) {
        r = r * 1103515245u + 12345u;
        const int32_t v = (int32_t)((r >> 16) % 2001) - 1000; /* room noise around -78 dBFS */
        quiet[i] = slot(v, (uint8_t)(r >> 8));                 /* floating low byte: random */
    }
}

static void test_quiet_room_passes(void)
{
    fill_quiet();
    TEST_ASSERT_EQUAL_INT(INMP_OK, inmp_check_format(quiet, 256));
}

static void test_byte_swapped_data_reads_loud_and_fails(void)
{
    fill_quiet();
    for (int i = 0; i < 256; i++) quiet[i] = (int32_t)__builtin_bswap32((uint32_t)quiet[i]);
    TEST_ASSERT_EQUAL_INT(INMP_ERR_BYTE_ORDER, inmp_check_format(quiet, 256));
}

static void test_byte_swapped_with_a_quiet_low_byte_fails(void)
{
    fill_quiet();
    for (int i = 0; i < 256; i++) {
        quiet[i] = (int32_t)__builtin_bswap32((uint32_t)slot(inmp_sample(quiet[i]), 0));
    }
    TEST_ASSERT_EQUAL_INT(INMP_ERR_BYTE_ORDER, inmp_check_format(quiet, 256));
}

static void test_right_aligned_data_fails(void)
{
    fill_quiet();
    int32_t ext[256];
    for (int i = 0; i < 256; i++) ext[i] = inmp_sample(quiet[i]); /* data a byte too low: varies by a few counts */
    TEST_ASSERT_EQUAL_INT(INMP_ERR_BYTE_ORDER, inmp_check_format(ext, 256));
}

static void test_large_offset_with_real_noise_passes(void)
{
    /* measured on the racket PCB: a -1.0e6 count offset that drifts for seconds after start-up */
    fill_quiet();
    for (int i = 0; i < 256; i++) quiet[i] = slot(inmp_sample(quiet[i]) - 1000000, 0);
    TEST_ASSERT_EQUAL_INT(INMP_OK, inmp_check_format(quiet, 256));
}

static void test_stuck_line_fails_even_with_a_noisy_low_byte(void)
{
    for (int i = 0; i < 256; i++) quiet[i] = slot(0, (uint8_t)i);
    TEST_ASSERT_EQUAL_INT(INMP_ERR_STUCK, inmp_check_format(quiet, 256));
    for (int i = 0; i < 256; i++) quiet[i] = slot(-1, 0xFF); /* SD pulled high */
    TEST_ASSERT_EQUAL_INT(INMP_ERR_STUCK, inmp_check_format(quiet, 256));
}

static void test_check_needs_enough_samples(void)
{
    fill_quiet();
    TEST_ASSERT_EQUAL_INT(INMP_ERR_ARG, inmp_check_format(quiet, 63));
    TEST_ASSERT_EQUAL_INT(INMP_ERR_ARG, inmp_check_format(NULL, 256));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_sample_drops_the_floating_low_byte_exactly);
    RUN_TEST(test_convert_counts_clipped_samples);
    RUN_TEST(test_quiet_room_passes);
    RUN_TEST(test_byte_swapped_data_reads_loud_and_fails);
    RUN_TEST(test_byte_swapped_with_a_quiet_low_byte_fails);
    RUN_TEST(test_large_offset_with_real_noise_passes);
    RUN_TEST(test_right_aligned_data_fails);
    RUN_TEST(test_stuck_line_fails_even_with_a_noisy_low_byte);
    RUN_TEST(test_check_needs_enough_samples);
    return UNITY_END();
}
