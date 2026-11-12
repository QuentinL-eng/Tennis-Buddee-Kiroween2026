/* rk_units: range codes -> scales, raw counts -> SI (requirement C-4). */
#include "unity.h"
#include "rk/config.h"
#include "rk/units.h"

#include <string.h>

void setUp(void) {}
void tearDown(void) {}

static int same_bits(float a, float b) { return memcmp(&a, &b, sizeof a) == 0; }

static void test_pinned_codes_give_real_clip_points(void)
{
    rk_scales_t s;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_scales_from_codes(RK_ACCEL_FS_CODE, RK_GYRO_FS_CODE, RK_HIGHG_FS_CODE, &s));
    /* 32767 counts: ~15.99 g, ~2293.7 dps, ~341.3 g (ADR 0004) */
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 156.81f, 32767.0f * s.accel_mps2_per_count);
    TEST_ASSERT_FLOAT_WITHIN(0.001f, 40.0326f, 32767.0f * s.gyro_rads_per_count);
    TEST_ASSERT_FLOAT_WITHIN(0.1f, 3347.3f, 32767.0f * s.highg_mps2_per_count);
}

static void test_every_accepted_code(void)
{
    /* datasheet DS14623 Rev 3 Table 3, in SI */
    const float accel_mg[4] = { 0.061f, 0.122f, 0.244f, 0.488f };
    const float highg_mg[5] = { 0.976f, 1.952f, 3.904f, 7.808f, 10.417f };
    const float gyro_mdps[5] = { 0, 8.75f, 17.5f, 35.0f, 70.0f };
    rk_scales_t s;
    for (uint8_t xl = 0; xl < 4; xl++) {
        for (uint8_t g = 1; g < 5; g++) {
            for (uint8_t hg = 0; hg < 5; hg++) {
                TEST_ASSERT_EQUAL_INT(RK_OK, rk_scales_from_codes(xl, g, hg, &s));
                TEST_ASSERT_FLOAT_WITHIN(1e-9f, accel_mg[xl] * 0.001f * 9.80665f, s.accel_mps2_per_count);
                TEST_ASSERT_FLOAT_WITHIN(1e-9f, gyro_mdps[g] * 0.001f * 0.0174532925f, s.gyro_rads_per_count);
                TEST_ASSERT_FLOAT_WITHIN(1e-8f, highg_mg[hg] * 0.001f * 9.80665f, s.highg_mps2_per_count);
            }
        }
    }
}

static void test_refused_codes(void)
{
    rk_scales_t s;
    /* gyro 000 is reserved; 101 (4000 dps) is refused until bench-verified (ADR 0004); 110, 111 undefined */
    const uint8_t bad_gyro[] = { 0, 5, 6, 7, 255 };
    for (size_t i = 0; i < sizeof bad_gyro; i++) {
        TEST_ASSERT_EQUAL_INT(RK_ERR_RANGE_CODE, rk_scales_from_codes(3, bad_gyro[i], 4, &s));
    }
    TEST_ASSERT_EQUAL_INT(RK_ERR_RANGE_CODE, rk_scales_from_codes(4, 4, 4, &s));
    TEST_ASSERT_EQUAL_INT(RK_ERR_RANGE_CODE, rk_scales_from_codes(3, 4, 5, &s));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_scales_from_codes(3, 4, 4, NULL));
}

static void test_raw_to_si(void)
{
    rk_scales_t s;
    rk_sample_t out;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_scales_from_codes(RK_ACCEL_FS_CODE, RK_GYRO_FS_CODE, RK_HIGHG_FS_CODE, &s));
    const int16_t raw[9] = { 2049, -2049, 32767, 0, -32768, 1000, 96, -96, 32767 };
    rk_sample_from_raw(raw, &s, &out);
    TEST_ASSERT_TRUE(same_bits(out.ax, 2049.0f * s.accel_mps2_per_count));
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 9.80665f, out.ax);       /* 2049 counts ~ 1 g at 0.488 mg/LSB */
    TEST_ASSERT_FLOAT_WITHIN(0.01f, -9.80665f, out.ay);
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 40.0336f, out.gy * -1.0f); /* -32768 counts = 2293.8 dps */
    TEST_ASSERT_TRUE(same_bits(out.gx, 0.0f));
    TEST_ASSERT_FLOAT_WITHIN(0.05f, 3347.3f, out.hz);        /* 32767 counts = 341.3 g, above the nominal 320 g */
    TEST_ASSERT_TRUE(out.hz > RK_HIGHG_RANGE_G * RK_STANDARD_GRAVITY);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_pinned_codes_give_real_clip_points);
    RUN_TEST(test_every_accepted_code);
    RUN_TEST(test_refused_codes);
    RUN_TEST(test_raw_to_si);
    return UNITY_END();
}
