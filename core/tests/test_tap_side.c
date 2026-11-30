/* Tap side: a gesture on the face (wide side, racket z) vs the edge (short side, racket y, 90 deg away).
 * Synthetic taps in the racket frame, gravity along z as when the racket lies face up. */
#include "unity.h"
#include "rk/config.h"
#include "rk/tap.h"

#include <stdint.h>

#define G RK_STANDARD_GRAVITY

static rk_tap_t t;
static uint32_t idx;
static int gestures, last_count, last_side;

void setUp(void)
{
    rk_tap_init(&t);
    idx = 1000;
    gestures = 0;
    last_count = 0;
    last_side = -1;
}
void tearDown(void) {}

/* one sample with `y_mg`, `z_mg` of jolt on top of gravity */
static void step(float y_mg, float z_mg)
{
    const float a[3] = { 0.0f, y_mg / 1000.0f * G, G + z_mg / 1000.0f * G };
    rk_tap_event_t ev;
    if (rk_tap_feed(&t, idx, a, 0.0f, &ev)) {
        gestures++;
        last_count = ev.count;
        last_side = ev.side;
    }
    idx++;
}

static void rest(int n)
{
    for (int i = 0; i < n; i++) step(0.0f, 0.0f);
}

/* A decaying ring of `amp` mg, split between the across-face (y) and face-normal (z) axes. */
static void tap(float amp, float y_share, float z_share)
{
    static const float shape[] = { 1.0f, -0.8f, 0.6f, -0.45f, 0.3f, -0.2f, 0.1f, -0.05f };
    for (unsigned i = 0; i < sizeof shape / sizeof shape[0]; i++)
        step(amp * y_share * shape[i], amp * z_share * shape[i]);
}

static void test_double_tap_on_the_face_is_face(void)
{
    rest(2000);
    tap(1500.0f, 0.1f, 1.0f); rest(150); tap(1300.0f, -0.2f, 1.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(2, last_count);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_FACE, last_side);
}

static void test_double_tap_on_the_edge_is_edge(void)
{
    rest(2000);
    tap(1500.0f, 1.0f, 0.2f); rest(150); tap(1300.0f, -1.0f, 0.1f);  /* either edge: sign does not matter */
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(2, last_count);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_EDGE, last_side);
}

static void test_taps_on_both_sides_are_unknown(void)
{
    rest(2000);
    tap(1500.0f, 0.0f, 1.0f); rest(150); tap(1500.0f, 1.0f, 0.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_UNKNOWN, last_side);
}

static void test_a_tap_at_45_degrees_is_unknown(void)
{
    rest(2000);
    tap(1500.0f, 0.7f, 0.7f); rest(150); tap(1500.0f, 0.7f, 0.7f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_UNKNOWN, last_side);
}

static void test_side_starts_fresh_for_each_gesture(void)
{
    rest(2000);
    tap(1500.0f, 0.0f, 1.0f); rest(150); tap(1500.0f, 1.0f, 0.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_UNKNOWN, last_side);
    tap(1500.0f, 1.0f, 0.0f); rest(150); tap(1500.0f, 1.0f, 0.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(2, gestures);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_EDGE, last_side);
}

/* Racket 2026-11-22: light taps on the edge measured 230-390 mg. */
static void test_a_light_double_tap_on_the_edge_is_found(void)
{
    rest(2000);
    tap(280.0f, 1.0f, 0.1f); rest(200); tap(250.0f, 1.0f, 0.1f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(2, last_count);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_EDGE, last_side);
}

/* The racket shakes after a tap at up to ~45% of it: that shake is not a second tap. */
static void test_the_shake_after_a_hard_tap_is_not_a_tap(void)
{
    rest(2000);
    tap(1500.0f, 0.1f, 1.0f); rest(120); tap(600.0f, 0.6f, 0.6f); rest(120); tap(500.0f, 0.1f, 1.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(1, last_count);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_FACE, last_side);
}

/* A light double's second tap measured 0.72-0.9 of the first. */
static void test_a_softer_second_tap_still_counts(void)
{
    rest(2000);
    tap(560.0f, 0.05f, 1.0f); rest(200); tap(400.0f, 0.05f, 1.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(2, last_count);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_FACE, last_side);
}

/* After the gesture gap the shadow is gone: a light tap alone counts again. */
static void test_a_light_tap_after_a_hard_gesture_counts(void)
{
    rest(2000);
    tap(1500.0f, 0.1f, 1.0f);
    rest(700);
    tap(260.0f, 1.0f, 0.1f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(2, gestures);
    TEST_ASSERT_EQUAL_INT(1, last_count);
    TEST_ASSERT_EQUAL_INT(RK_TAP_SIDE_EDGE, last_side);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_a_light_double_tap_on_the_edge_is_found);
    RUN_TEST(test_the_shake_after_a_hard_tap_is_not_a_tap);
    RUN_TEST(test_a_softer_second_tap_still_counts);
    RUN_TEST(test_a_light_tap_after_a_hard_gesture_counts);
    RUN_TEST(test_double_tap_on_the_face_is_face);
    RUN_TEST(test_double_tap_on_the_edge_is_edge);
    RUN_TEST(test_taps_on_both_sides_are_unknown);
    RUN_TEST(test_a_tap_at_45_degrees_is_unknown);
    RUN_TEST(test_side_starts_fresh_for_each_gesture);
    return UNITY_END();
}
