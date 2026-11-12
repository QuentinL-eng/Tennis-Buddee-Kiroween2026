/* config.h compiles under the project flags and its derived values hold in C (requirement C-2).
 * The expected floats below are the float32 values printed in the generated views, compared exactly,
 * so C, Python and Swift are proven to hold bit-identical constants. */
#include "unity.h"
#include "rk/config.h"
#include "config_expect.h"

#include <string.h>

_Static_assert(RK_WINDOW_SAMPLES == 448, "window is 384 + 64 samples");
_Static_assert(RK_SAMPLE_RATE_HZ == 1000, "1 kHz sampling");

static const float default_matrix[9] = RK_DEFAULT_SENSOR_TO_RACKET;

void setUp(void) {}
void tearDown(void) {}

static int same_bits(float a, float b)
{
    return memcmp(&a, &b, sizeof a) == 0;
}

static void test_floats_match_generated_views(void)
{
    /* EXPECT_* = the generator's float32 values, i.e. what the Python and Swift views hold */
    TEST_ASSERT_TRUE(same_bits(RK_STANDARD_GRAVITY, EXPECT_STANDARD_GRAVITY));
    TEST_ASSERT_TRUE(same_bits(RK_DEG_TO_RAD, EXPECT_DEG_TO_RAD));
    TEST_ASSERT_TRUE(same_bits(RK_RACKET_LENGTH_M, EXPECT_RACKET_LENGTH_M));
    TEST_ASSERT_TRUE(same_bits(RK_SWEET_SPOT_DISTANCE_M, EXPECT_SWEET_SPOT_DISTANCE_M));
    TEST_ASSERT_TRUE(same_bits(RK_SWING_RADIUS_M, EXPECT_SWING_RADIUS_M));
}

static void test_default_matrix_rows(void)
{
    const float expected[9] = { 0, -1, 0, -1, 0, 0, 0, 0, -1 };
    TEST_ASSERT_EQUAL_FLOAT_ARRAY(expected, default_matrix, 9);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_floats_match_generated_views);
    RUN_TEST(test_default_matrix_rows);
    return UNITY_END();
}
