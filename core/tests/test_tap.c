/* Tap gestures (requirement FW-12, firmware task 14): synthetic tap trains. Real recordings: replay/ and
 * fixtures/taps_*.bin through rk_pipeline (tap events must appear for the tap fixture and never for the swing and
 * impact fixtures). */
#include "unity.h"
#include "rk/config.h"
#include "rk/tap.h"

#include <stdint.h>

#define G RK_STANDARD_GRAVITY

static rk_tap_t t;
static uint32_t idx;
static int gestures, last_count;
static uint32_t last_gesture_at;

void setUp(void)
{
    rk_tap_init(&t);
    idx = 1000;
    gestures = 0;
    last_count = 0;
}
void tearDown(void) {}

static void step(float az_mg_extra, float gyro)
{
    const float a[3] = { 0.0f, 0.0f, G + az_mg_extra / 1000.0f * G };
    rk_tap_event_t ev;
    if (rk_tap_feed(&t, idx, a, gyro, &ev)) {
        gestures++;
        last_count = ev.count;
        last_gesture_at = idx;
    }
    idx++;
}

static void rest(int n)
{
    for (int i = 0; i < n; i++) step(0.0f, 0.0f);
}

static void rest_gyro(int n, float gyro)
{
    for (int i = 0; i < n; i++) step(0.0f, gyro);
}

/* A tap: a decaying ring of `amp` mg on the handle, about 8 ms long. */
static void tap(float amp)
{
    static const float shape[] = { 1.0f, -0.8f, 0.6f, -0.45f, 0.3f, -0.2f, 0.1f, -0.05f };
    for (unsigned i = 0; i < sizeof shape / sizeof shape[0]; i++) step(amp * shape[i], 0.0f);
}

static void test_single_tap_is_emitted_after_the_gap(void)
{
    rest(2000);
    tap(1500.0f);
    const uint32_t end = idx;
    rest(600);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(1, last_count);
    TEST_ASSERT_TRUE(last_gesture_at > end + RK_TAP_GAP_MS - 20 && last_gesture_at < end + RK_TAP_GAP_MS + 20);
}

static void test_double_and_triple(void)
{
    rest(2000);
    tap(1500.0f); rest(150); tap(1200.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(2, last_count);
    tap(1500.0f); rest(150); tap(1500.0f); rest(200); tap(900.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(2, gestures);
    TEST_ASSERT_EQUAL_INT(3, last_count);
}

static void test_taps_further_apart_than_the_gap_are_separate_gestures(void)
{
    rest(2000);
    tap(1500.0f); rest(600); tap(1500.0f); rest(600);
    TEST_ASSERT_EQUAL_INT(2, gestures);
    TEST_ASSERT_EQUAL_INT(1, last_count);
}

static void test_four_taps_are_refused_whole_not_cut_to_a_triple(void)
{
    rest(2000);
    for (int i = 0; i < 4; i++) { tap(1500.0f); rest(150); }
    rest(700);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    TEST_ASSERT_EQUAL_UINT32(4, t.rejected);
    for (int i = 0; i < 6; i++) { tap(1500.0f); rest(150); } /* a longer burst: still nothing, not a stray single */
    rest(700);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    tap(1500.0f); rest(700); /* and the detector works again afterwards */
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(1, last_count);
}

static void test_small_jolts_and_slow_drift_are_not_taps(void)
{
    rest(2000);
    tap(0.75f * (float)RK_TAP_TRIGGER_MG); rest(600); /* under the trigger */
    TEST_ASSERT_EQUAL_INT(0, gestures);
    for (int i = 0; i < 3000; i++) step((float)i * 0.1f, 0.0f); /* posture drifts by 300 mg over 3 s */
    for (int i = 3000; i > 0; i--) step((float)i * 0.1f, 0.0f); /* and back */
    rest(600);
    TEST_ASSERT_EQUAL_INT(0, gestures);
}

static void test_two_jolts_inside_the_refractory_time_are_one_tap(void)
{
    rest(2000);
    tap(1500.0f); rest(40); tap(1500.0f);
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures);
    TEST_ASSERT_EQUAL_INT(1, last_count);
}

static void test_a_tap_during_a_swing_or_just_after_is_refused(void)
{
    rest(2000);
    rest_gyro(100, 8.0f); /* swinging */
    tap(1500.0f);
    rest_gyro(50, 8.0f);
    rest(600);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    rest_gyro(1, 8.0f);
    rest(200); /* 200 ms of calm: still inside the 300 ms hold */
    tap(1500.0f); rest(600);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    rest_gyro(1, 8.0f);
    rest(400); /* 400 ms of calm: allowed */
    tap(1500.0f); rest(600);
    TEST_ASSERT_EQUAL_INT(1, gestures);
}

static void test_a_swing_while_a_gesture_is_open_drops_it(void)
{
    rest(2000);
    tap(1500.0f); rest(150);
    rest_gyro(20, 8.0f);
    rest(800);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    TEST_ASSERT_EQUAL_UINT32(1, t.rejected);
}

static void test_no_taps_for_two_and_a_half_seconds_after_a_ball_hit(void)
{
    rest(2000);
    rk_tap_note_hit(&t, idx);
    rest(1000);
    tap(1500.0f); rest(600);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    rest(1500); /* now 3.2 s after the hit */
    tap(1500.0f); rest(600);
    TEST_ASSERT_EQUAL_INT(1, gestures);
}

static void test_a_jolt_near_the_rail_is_a_ball_impact_not_a_tap(void)
{
    rest(2000);
    tap(13000.0f); rest(600);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    TEST_ASSERT_EQUAL_UINT32(1, t.rejected);
}

static void test_a_gap_in_the_stream_closes_an_open_jolt_without_a_tap(void)
{
    rest(2000);
    step(1500.0f, 0.0f);
    step(-1200.0f, 0.0f);
    idx += 500; /* half a second of lost samples while the jolt was open */
    rest(1000);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    idx += 500; /* another long gap, after which the racket rests 800 mg differently: a new posture, not a jolt */
    for (int i = 0; i < 1000; i++) step(800.0f, 0.0f);
    TEST_ASSERT_EQUAL_INT(0, gestures);
}

static void test_after_a_gap_the_baseline_settles_before_a_jolt_can_open(void)
{
    /* room_labeled_22 and the robot runs: the racket moved (or vibrated) while samples were lost */
    rest(2000);
    idx += 20;           /* 20 lost samples */
    tap(1500.0f);        /* a jolt right after the gap: not trusted */
    rest(600);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    idx += 20;
    rest(200);           /* 200 ms of real samples: settled */
    tap(1500.0f);
    rest(600);
    TEST_ASSERT_EQUAL_INT(1, gestures);
}

static void test_a_ball_impact_the_detector_missed_still_starts_the_rally_hold(void)
{
    /* room_labeled_22 hit 10: a light volley (no fast swing, so no rk_impact event) whose ring-down read as a triple */
    rest(2000);
    tap(13000.0f);       /* the contact itself: over the 12 g limit */
    rest(150);
    tap(1500.0f);        /* ring-down / follow-through jolts */
    rest(150);
    tap(1500.0f);
    rest(600);
    TEST_ASSERT_EQUAL_INT(0, gestures);
    rest(2500);
    tap(1500.0f);
    rest(600);
    TEST_ASSERT_EQUAL_INT(1, gestures);
}

static void test_index_wrap_around(void)
{
    idx = 0xFFFFFF00u;
    rest(2000);
    tap(1500.0f); rest(600);
    TEST_ASSERT_EQUAL_INT(1, gestures);
}

static void test_a_long_press_is_closed_at_the_maximum_length(void)
{
    rest(2000);
    for (int i = 0; i < 80; i++) step(600.0f, 0.0f); /* a step of 600 mg that stays */
    rest(700);
    TEST_ASSERT_EQUAL_INT(1, gestures); /* old behaviour: counted once at 25 ms, not once per sample */
    TEST_ASSERT_EQUAL_INT(1, last_count);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_single_tap_is_emitted_after_the_gap);
    RUN_TEST(test_double_and_triple);
    RUN_TEST(test_taps_further_apart_than_the_gap_are_separate_gestures);
    RUN_TEST(test_four_taps_are_refused_whole_not_cut_to_a_triple);
    RUN_TEST(test_small_jolts_and_slow_drift_are_not_taps);
    RUN_TEST(test_two_jolts_inside_the_refractory_time_are_one_tap);
    RUN_TEST(test_a_tap_during_a_swing_or_just_after_is_refused);
    RUN_TEST(test_a_swing_while_a_gesture_is_open_drops_it);
    RUN_TEST(test_no_taps_for_two_and_a_half_seconds_after_a_ball_hit);
    RUN_TEST(test_a_jolt_near_the_rail_is_a_ball_impact_not_a_tap);
    RUN_TEST(test_a_gap_in_the_stream_closes_an_open_jolt_without_a_tap);
    RUN_TEST(test_after_a_gap_the_baseline_settles_before_a_jolt_can_open);
    RUN_TEST(test_a_ball_impact_the_detector_missed_still_starts_the_rally_hold);
    RUN_TEST(test_index_wrap_around);
    RUN_TEST(test_a_long_press_is_closed_at_the_maximum_length);
    return UNITY_END();
}
