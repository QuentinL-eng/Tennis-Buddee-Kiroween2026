/* Sensor-to-racket rotation (requirement C-6). */
#include "unity.h"
#include "rk/config.h"
#include "rk/frame.h"

void setUp(void) {}
void tearDown(void) {}

static const float DEFAULT_M[9] = RK_DEFAULT_SENSOR_TO_RACKET;

static void test_default_matrix_accepted(void)
{
    rk_frame_t f;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_frame_init(&f, DEFAULT_M));
}

static void test_default_matrix_maps_axes(void)
{
    rk_frame_t f;
    rk_frame_init(&f, DEFAULT_M);
    /* rows (0,-1,0), (-1,0,0), (0,0,-1): sensor +y -> racket -x, sensor +x -> racket -y, sensor +z -> racket -z */
    float v[3] = { 0, 1, 0 }, out[3];
    rk_frame_apply(&f, v, out);
    TEST_ASSERT_EQUAL_FLOAT(-1, out[0]); TEST_ASSERT_EQUAL_FLOAT(0, out[1]); TEST_ASSERT_EQUAL_FLOAT(0, out[2]);
    float w[3] = { 1, 0, 0 };
    rk_frame_apply(&f, w, out);
    TEST_ASSERT_EQUAL_FLOAT(0, out[0]); TEST_ASSERT_EQUAL_FLOAT(-1, out[1]); TEST_ASSERT_EQUAL_FLOAT(0, out[2]);
    /* racket lying face-up: gravity reaction +1 g on racket +z, so the sensor reads -1 g on its z */
    float g[3] = { 0, 0, -9.80665f };
    rk_frame_apply(&f, g, g); /* in place */
    TEST_ASSERT_EQUAL_FLOAT(9.80665f, g[2]);
}

static void test_sample_rotates_all_three_vectors(void)
{
    rk_frame_t f;
    rk_frame_init(&f, DEFAULT_M);
    rk_sample_t s = { 1, 2, 3, 4, 5, 6, 7, 8, 9 }, out;
    rk_frame_sample(&f, &s, &out);
    TEST_ASSERT_EQUAL_FLOAT(-2, out.ax); TEST_ASSERT_EQUAL_FLOAT(-1, out.ay); TEST_ASSERT_EQUAL_FLOAT(-3, out.az);
    TEST_ASSERT_EQUAL_FLOAT(-5, out.gx); TEST_ASSERT_EQUAL_FLOAT(-4, out.gy); TEST_ASSERT_EQUAL_FLOAT(-6, out.gz);
    TEST_ASSERT_EQUAL_FLOAT(-8, out.hx); TEST_ASSERT_EQUAL_FLOAT(-7, out.hy); TEST_ASSERT_EQUAL_FLOAT(-9, out.hz);
}

static void test_quantised_rotation_accepted(void)
{
    /* 30 deg about z, entries rounded to 1/32767 as the protocol sends them */
    const float q = 1.0f / 32767.0f;
    const float m[9] = { 28377 * q, -16384 * q, 0, 16384 * q, 28377 * q, 0, 0, 0, 32767 * q };
    rk_frame_t f;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_frame_init(&f, m));
}

static void test_non_rotations_refused(void)
{
    rk_frame_t f;
    const float reflection[9] = { 0, -1, 0, -1, 0, 0, 0, 0, 1 }; /* det -1: the "silent sign flip" bug */
    const float scaled[9] = { 1.01f, 0, 0, 0, 1.01f, 0, 0, 0, 1.01f };
    const float skewed[9] = { 1, 0.01f, 0, 0, 1, 0, 0, 0, 1 };
    const float zero[9] = { 0 };
    const float nan_m[9] = { __builtin_nanf(""), 0, 0, 0, 1, 0, 0, 0, 1 };
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_ROTATION, rk_frame_init(&f, reflection));
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_ROTATION, rk_frame_init(&f, scaled));
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_ROTATION, rk_frame_init(&f, skewed));
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_ROTATION, rk_frame_init(&f, zero));
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_ROTATION, rk_frame_init(&f, nan_m));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_frame_init(&f, NULL));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_default_matrix_accepted);
    RUN_TEST(test_default_matrix_maps_axes);
    RUN_TEST(test_sample_rotates_all_three_vectors);
    RUN_TEST(test_quantised_rotation_accepted);
    RUN_TEST(test_non_rotations_refused);
    return UNITY_END();
}
