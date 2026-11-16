/* Impact detection (requirements C-7, C-8), synthetic traces. */
#include "unity.h"
#include "rk/config.h"
#include "rk/impact.h"

#include <string.h>

#define G RK_STANDARD_GRAVITY

void setUp(void) {}
void tearDown(void) {}

/* A swing trace: gyro magnitude `rate` (rad/s) on z, high-g quiet at 1 g except one step at `hit`. */
typedef struct {
    float rate;
    uint32_t hit;  /* index of the step, or 0 for none */
    float step_g;  /* size of the step in g */
} trace_t;

static rk_sample_t sample_at(const trace_t *t, uint32_t i)
{
    rk_sample_t s;
    memset(&s, 0, sizeof s);
    s.gz = t->rate;
    s.hz = G;
    if (t->hit && i >= t->hit && i < t->hit + 5) {
        s.hz = G + t->step_g * G; /* the step lands at `hit` and holds a few samples */
    }
    return s;
}

/* Feed indices [from, to); return how many impacts fired and record the first. */
static int run(rk_impact_det_t *d, const trace_t *t, uint32_t from, uint32_t to, rk_impact_t *first)
{
    int n = 0;
    for (uint32_t i = from; i < to; i++) {
        rk_sample_t s = sample_at(t, i);
        rk_impact_t ev;
        if (rk_impact_feed(d, i, &s, &ev)) {
            if (n++ == 0) *first = ev;
        }
    }
    return n;
}

static const float FAST = 10.0f; /* rad/s, ~570 dps: well above the 290 dps gate */
static const float SLOW = 1.0f;  /* rad/s, ~57 dps: racket barely moving, below the mic swing gate */
static const float BLOCK = 3.0f; /* rad/s, ~170 dps: a block, above the 2 rad/s mic gate, below the 290 dps one */

static void test_highg_jump_during_swing_fires_once(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t t = { FAST, 500, 15.0f };
    rk_impact_t ev;
    TEST_ASSERT_EQUAL_INT(1, run(&d, &t, 1, 1000, &ev));
    TEST_ASSERT_EQUAL_UINT32(500, ev.sample_index);
    TEST_ASSERT_EQUAL_INT(RK_DETECTOR_HIGHG_JUMP, ev.detector);
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 15.0f * G, ev.jump_mps2);
}

static void test_same_jump_without_swing_does_not_fire(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t t = { SLOW, 500, 15.0f };
    rk_impact_t ev;
    TEST_ASSERT_EQUAL_INT(0, run(&d, &t, 1, 1000, &ev));
}

static void test_small_jump_alone_does_not_fire(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t t = { FAST, 500, 5.0f }; /* above the mic-confirm size, below the 10 g swing threshold */
    rk_impact_t ev;
    TEST_ASSERT_EQUAL_INT(0, run(&d, &t, 1, 1000, &ev));
}

static void test_refractory_suppresses_ring_down(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t a = { FAST, 500, 15.0f };
    rk_impact_t ev;
    TEST_ASSERT_EQUAL_INT(1, run(&d, &a, 1, 550, &ev));
    trace_t b = { FAST, 550, 15.0f }; /* second step 50 samples later: same hit ringing */
    TEST_ASSERT_EQUAL_INT(0, run(&d, &b, 550, 600, &ev));
    trace_t c = { FAST, 700, 15.0f }; /* 200 samples later: a new hit */
    TEST_ASSERT_EQUAL_INT(1, run(&d, &c, 600, 800, &ev));
    TEST_ASSERT_EQUAL_UINT32(700, ev.sample_index);
}

static void test_no_jump_measured_across_a_gap(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    rk_impact_t ev;
    rk_sample_t quiet, loud;
    memset(&quiet, 0, sizeof quiet);
    quiet.gz = FAST;
    quiet.hz = G;
    loud = quiet;
    loud.hz = 20.0f * G;
    TEST_ASSERT_FALSE(rk_impact_feed(&d, 10, &quiet, &ev));
    TEST_ASSERT_FALSE(rk_impact_feed(&d, 15, &loud, &ev)); /* 4 samples lost: no step can be measured */
    TEST_ASSERT_FALSE(rk_impact_feed(&d, 16, &loud, &ev));
}

static void test_mic_then_small_jump_confirms(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t t = { BLOCK, 510, 5.0f }; /* a block: barely swinging, small step */
    rk_impact_t ev;
    TEST_ASSERT_EQUAL_INT(0, run(&d, &t, 1, 500, &ev));
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 500, &ev));
    TEST_ASSERT_EQUAL_INT(1, run(&d, &t, 500, 600, &ev));
    TEST_ASSERT_EQUAL_UINT32(510, ev.sample_index);
    TEST_ASSERT_EQUAL_INT(RK_DETECTOR_MIC_CONFIRMED, ev.detector);
}

static void test_small_jump_then_late_mic_confirms(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t t = { BLOCK, 500, 5.0f };
    rk_impact_t ev;
    TEST_ASSERT_EQUAL_INT(0, run(&d, &t, 1, 512, &ev));
    TEST_ASSERT_TRUE(rk_impact_mic(&d, 512, &ev)); /* audio arrives 12 ms after the step */
    TEST_ASSERT_EQUAL_UINT32(500, ev.sample_index);
    TEST_ASSERT_EQUAL_INT(RK_DETECTOR_MIC_CONFIRMED, ev.detector);
}

static void test_mic_alone_or_too_late_does_not_fire(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t quiet = { SLOW, 0, 0 };
    rk_impact_t ev;
    run(&d, &quiet, 1, 500, &ev);
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 500, &ev));
    TEST_ASSERT_EQUAL_INT(0, run(&d, &quiet, 500, 600, &ev)); /* nothing confirms it */
    trace_t late = { SLOW, 650, 5.0f };                      /* a step 150 samples after the trigger */
    TEST_ASSERT_EQUAL_INT(0, run(&d, &late, 600, 700, &ev));
    trace_t old = { SLOW, 720, 5.0f };
    TEST_ASSERT_EQUAL_INT(0, run(&d, &old, 700, 800, &ev));
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 800, &ev)); /* step was 80 samples ago: too old to confirm */
}

static void test_mic_after_highg_hit_is_not_a_second_shot(void)
{
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t t = { FAST, 500, 15.0f };
    rk_impact_t ev;
    TEST_ASSERT_EQUAL_INT(1, run(&d, &t, 1, 505, &ev));
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 505, &ev));
    TEST_ASSERT_EQUAL_INT(0, run(&d, &t, 505, 600, &ev));
}

/* Bench, 2026-11-12: single taps on a still racket made a click and a 4-8 g jolt and were reported as hits. */
static void test_tap_on_still_racket_is_not_a_mic_hit(void)
{
    rk_impact_t ev;
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t t = { SLOW, 510, 6.0f };
    TEST_ASSERT_EQUAL_INT(0, run(&d, &t, 1, 500, &ev));
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 500, &ev)); /* trigger first */
    TEST_ASSERT_EQUAL_INT(0, run(&d, &t, 500, 600, &ev));

    rk_impact_init(&d);
    trace_t u = { SLOW, 500, 6.0f };
    TEST_ASSERT_EQUAL_INT(0, run(&d, &u, 1, 512, &ev));
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 512, &ev)); /* jolt first, late trigger */
}

static void test_mic_gate_looks_back_300_samples(void)
{
    rk_impact_t ev;
    rk_impact_det_t d;
    rk_impact_init(&d);
    trace_t moving = { BLOCK, 0, 0 };
    run(&d, &moving, 1, 200, &ev); /* last movement at sample 199 */
    trace_t still = { SLOW, 0, 0 };
    run(&d, &still, 200, 490, &ev);
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 490, &ev));
    trace_t in_time = { SLOW, 495, 5.0f }; /* 296 samples after the movement: counts */
    TEST_ASSERT_EQUAL_INT(1, run(&d, &in_time, 490, 600, &ev));

    rk_impact_init(&d);
    run(&d, &moving, 1, 200, &ev);
    run(&d, &still, 200, 495, &ev);
    TEST_ASSERT_FALSE(rk_impact_mic(&d, 495, &ev));
    trace_t too_late = { SLOW, 505, 5.0f }; /* 306 samples after: the racket was still */
    TEST_ASSERT_EQUAL_INT(0, run(&d, &too_late, 495, 600, &ev));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_tap_on_still_racket_is_not_a_mic_hit);
    RUN_TEST(test_mic_gate_looks_back_300_samples);
    RUN_TEST(test_highg_jump_during_swing_fires_once);
    RUN_TEST(test_same_jump_without_swing_does_not_fire);
    RUN_TEST(test_small_jump_alone_does_not_fire);
    RUN_TEST(test_refractory_suppresses_ring_down);
    RUN_TEST(test_no_jump_measured_across_a_gap);
    RUN_TEST(test_mic_then_small_jump_confirms);
    RUN_TEST(test_small_jump_then_late_mic_confirms);
    RUN_TEST(test_mic_alone_or_too_late_does_not_fire);
    RUN_TEST(test_mic_after_highg_hit_is_not_a_second_shot);
    return UNITY_END();
}
