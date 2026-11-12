/* History ring, window extraction and packing (requirements C-9, C-10, C-11). */
#include "unity.h"
#include "rk/config.h"
#include "rk/window.h"

#include <string.h>

void setUp(void) {}
void tearDown(void) {}

static rk_history_t hist; /* test-only global: too big for the stack under ASan */
static rk_window_t win;
static int16_t packed[RK_WINDOW_SAMPLES][9];

static rk_scales_t scales(void)
{
    rk_scales_t s;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_scales_from_codes(RK_ACCEL_FS_CODE, RK_GYRO_FS_CODE, RK_HIGHG_FS_CODE, &s));
    return s;
}

/* Deterministic raw counts for sample i, channel c. */
static int16_t raw_of(uint32_t i, int c)
{
    return (int16_t)((int32_t)((i * 7919u + (uint32_t)c * 104729u) % 60001u) - 30000);
}

static void push_raw(uint32_t i, const rk_scales_t *sc)
{
    int16_t raw[9];
    for (int c = 0; c < 9; c++) raw[c] = raw_of(i, c);
    rk_sample_t s;
    rk_sample_from_raw(raw, sc, &s);
    rk_history_push(&hist, i, &s);
}

static void test_window_is_448_samples_with_impact_at_384(void)
{
    rk_scales_t sc = scales();
    rk_history_init(&hist);
    for (uint32_t i = 700; i < 1064; i++) push_raw(i, &sc); /* window for impact 1100 spans 716..1163 */
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_READY, rk_window_extract(&hist, 1100, &sc, &win));
    for (uint32_t i = 1064; i <= 1163; i++) push_raw(i, &sc); /* impact 1100: needs up to 1163 */
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_window_extract(&hist, 1100, &sc, &win));
    TEST_ASSERT_EQUAL_UINT32(1100 - 384, win.first_index);
    TEST_ASSERT_EQUAL_UINT16(0, win.missing);
    /* sample at window position 384 is the impact sample */
    rk_sample_t expect;
    int16_t raw[9];
    for (int c = 0; c < 9; c++) raw[c] = raw_of(1100, c);
    rk_sample_from_raw(raw, &sc, &expect);
    TEST_ASSERT_EQUAL_MEMORY(&expect, &win.s[RK_WINDOW_PRE_SAMPLES], sizeof expect);
}

static void test_not_ready_and_too_old(void)
{
    rk_scales_t sc = scales();
    rk_history_init(&hist);
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_READY, rk_window_extract(&hist, 500, &sc, &win));
    for (uint32_t i = 0; i < 2000; i++) push_raw(i, &sc);
    TEST_ASSERT_EQUAL_INT(RK_ERR_TOO_OLD, rk_window_extract(&hist, 900, &sc, &win)); /* ring holds 1488..1999 */
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_window_extract(&hist, 1936, &sc, &win));
}

static void test_gap_is_zero_filled_and_counted(void)
{
    rk_scales_t sc = scales();
    rk_history_init(&hist);
    for (uint32_t i = 0; i < 600; i++) {
        if (i >= 300 && i < 310) continue; /* 10 samples lost */
        push_raw(i, &sc);
    }
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_window_extract(&hist, 500, &sc, &win));
    TEST_ASSERT_EQUAL_UINT16(10, win.missing);
    rk_sample_t zero;
    memset(&zero, 0, sizeof zero);
    TEST_ASSERT_EQUAL_MEMORY(&zero, &win.s[300 - win.first_index], sizeof zero);
}

static void test_saturation_flags(void)
{
    rk_scales_t sc = scales();
    rk_history_init(&hist);
    rk_sample_t s;
    memset(&s, 0, sizeof s);
    for (uint32_t i = 0; i < 600; i++) rk_history_push(&hist, i, &s);
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_window_extract(&hist, 500, &sc, &win));
    TEST_ASSERT_EQUAL_UINT8(0, win.saturation);
    s.gx = 32767.0f * sc.gyro_rads_per_count;  /* gyro at its clip point */
    s.hy = -32200.0f * sc.highg_mps2_per_count; /* high-g at 98.3% */
    rk_history_push(&hist, 600, &s);
    memset(&s, 0, sizeof s);
    for (uint32_t i = 601; i < 700; i++) rk_history_push(&hist, i, &s);
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_window_extract(&hist, 600, &sc, &win));
    TEST_ASSERT_EQUAL_UINT8(RK_SAT_GYRO | RK_SAT_HIGHG, win.saturation);
}

static void test_pack_reproduces_raw_counts_exactly(void)
{
    rk_scales_t sc = scales();
    rk_history_init(&hist);
    for (uint32_t i = 0; i < 600; i++) push_raw(i, &sc);
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_window_extract(&hist, 500, &sc, &win));
    TEST_ASSERT_EQUAL_UINT32(0, rk_window_pack(&win, &sc, packed));
    for (uint32_t k = 0; k < RK_WINDOW_SAMPLES; k++) {
        for (int c = 0; c < 9; c++) {
            TEST_ASSERT_EQUAL_INT16(raw_of(win.first_index + k, c), packed[k][c]);
        }
    }
}

static void test_pack_extremes_and_clamping(void)
{
    rk_scales_t sc = scales();
    memset(&win, 0, sizeof win);
    win.s[0].ax = 32767.0f * sc.accel_mps2_per_count;
    win.s[0].ay = -32768.0f * sc.accel_mps2_per_count;
    win.s[1].gz = 40000.0f * sc.gyro_rads_per_count; /* beyond int16: cannot come from the sensor */
    win.s[2].hx = __builtin_nanf("");
    TEST_ASSERT_EQUAL_UINT32(2, rk_window_pack(&win, &sc, packed));
    TEST_ASSERT_EQUAL_INT16(32767, packed[0][0]);
    TEST_ASSERT_EQUAL_INT16(-32768, packed[0][1]);
    TEST_ASSERT_EQUAL_INT16(32767, packed[1][5]);
    TEST_ASSERT_EQUAL_INT16(0, packed[2][6]);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_window_is_448_samples_with_impact_at_384);
    RUN_TEST(test_not_ready_and_too_old);
    RUN_TEST(test_gap_is_zero_filled_and_counted);
    RUN_TEST(test_saturation_flags);
    RUN_TEST(test_pack_reproduces_raw_counts_exactly);
    RUN_TEST(test_pack_extremes_and_clamping);
    return UNITY_END();
}
