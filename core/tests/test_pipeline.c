/* The per-sample pipeline (requirements C-13, FW-10). */
#include "unity.h"
#include "rk/config.h"
#include "rk/pipeline.h"

#include <string.h>

#define G RK_STANDARD_GRAVITY

void setUp(void) {}
void tearDown(void) {}

static rk_pipeline_t pipe; /* ~40 KB: static, as on the racket */
static const float MATRIX[9] = RK_DEFAULT_SENSOR_TO_RACKET;

static rk_scales_t scales(void)
{
    rk_scales_t s;
    rk_scales_from_codes(RK_ACCEL_FS_CODE, RK_GYRO_FS_CODE, RK_HIGHG_FS_CODE, &s);
    return s;
}

/* Racket lying still face up (sensor z reads -1 g with the default matrix), swinging about z when `rate` > 0,
 * with a 15 g high-g step at `hit`. */
static rk_sample_t sample(uint32_t i, float rate, uint32_t hit)
{
    rk_sample_t s;
    memset(&s, 0, sizeof s);
    s.az = -G;
    s.gz = rate;
    s.hz = -G;
    if (hit && i >= hit && i < hit + 5) s.hz = -16.0f * G;
    return s;
}

static void test_swing_hit_gives_impact_then_window(void)
{
    rk_scales_t sc = scales();
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_pipeline_init(&pipe, &sc, MATRIX));
    rk_pipeline_events_t ev;
    int impacts = 0, windows = 0;
    uint32_t impact_at = 0, window_at = 0;
    for (uint32_t i = 1; i < 1500; i++) {
        rk_sample_t s = sample(i, 10.0f, 1000);
        TEST_ASSERT_EQUAL_INT(RK_OK, rk_pipeline_feed(&pipe, i, &s, &ev));
        TEST_ASSERT_EQUAL(i == 1, ev.orient_restarted);
        if (ev.impact) { impacts++; impact_at = ev.impact_event.sample_index; }
        if (ev.window_ready) { windows++; window_at = i; }
    }
    TEST_ASSERT_EQUAL_INT(1, impacts);
    TEST_ASSERT_EQUAL_UINT32(1000, impact_at);
    TEST_ASSERT_EQUAL_INT(1, windows);
    TEST_ASSERT_EQUAL_UINT32(1000 + RK_WINDOW_POST_SAMPLES - 1, window_at); /* as soon as the last sample exists */
    TEST_ASSERT_EQUAL_UINT32(1000 - RK_WINDOW_PRE_SAMPLES, pipe.window.first_index);
    TEST_ASSERT_EQUAL_FLOAT(-16.0f * G, pipe.window.s[RK_WINDOW_PRE_SAMPLES].hz); /* sensor frame, impact at 384 */
    TEST_ASSERT_EQUAL_UINT16(0, pipe.window.missing);
}

static void test_still_racket_gives_no_events_and_gravity_up(void)
{
    rk_scales_t sc = scales();
    rk_pipeline_init(&pipe, &sc, MATRIX);
    rk_pipeline_events_t ev;
    for (uint32_t i = 1; i < 2000; i++) {
        rk_sample_t s = sample(i, 0.0f, 0);
        rk_pipeline_feed(&pipe, i, &s, &ev);
        TEST_ASSERT_FALSE(ev.impact || ev.window_ready);
    }
    float up[3];
    rk_orient_up(&pipe.orient, up);
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 1.0f, up[2]); /* face up: world up = racket +z */
}

static void test_gap_restarts_orientation_and_drops_a_broken_window(void)
{
    rk_scales_t sc = scales();
    rk_pipeline_init(&pipe, &sc, MATRIX);
    rk_pipeline_events_t ev;
    for (uint32_t i = 1; i <= 1010; i++) {
        rk_sample_t s = sample(i, 10.0f, 1000);
        rk_pipeline_feed(&pipe, i, &s, &ev);
    }
    /* link to the sampler lost 2000 samples: the pending window can never be completed */
    rk_sample_t s = sample(3011, 0.0f, 0);
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_pipeline_feed(&pipe, 3011, &s, &ev));
    TEST_ASSERT_TRUE(ev.orient_restarted);
    TEST_ASSERT_TRUE(ev.window_dropped);
    TEST_ASSERT_FALSE(ev.window_ready);
}

static void test_bad_input(void)
{
    rk_scales_t sc = scales();
    rk_pipeline_init(&pipe, &sc, MATRIX);
    rk_pipeline_events_t ev;
    rk_sample_t s = sample(1, 0.0f, 0);
    rk_pipeline_feed(&pipe, 10, &s, &ev);
    TEST_ASSERT_EQUAL_INT(RK_ERR_DT, rk_pipeline_feed(&pipe, 10, &s, &ev)); /* repeated index */
    TEST_ASSERT_EQUAL_INT(RK_ERR_DT, rk_pipeline_feed(&pipe, 9, &s, &ev));  /* backwards */
    s.gx = __builtin_nanf("");
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_pipeline_feed(&pipe, 11, &s, &ev));
    const float reflection[9] = { 0, -1, 0, -1, 0, 0, 0, 0, 1 };
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_ROTATION, rk_pipeline_init(&pipe, &sc, reflection));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_swing_hit_gives_impact_then_window);
    RUN_TEST(test_still_racket_gives_no_events_and_gravity_up);
    RUN_TEST(test_gap_restarts_orientation_and_drops_a_broken_window);
    RUN_TEST(test_bad_input);
    return UNITY_END();
}
