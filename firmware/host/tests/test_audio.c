/* Firmware task 15: mic trigger logic on synthetic audio (FW-6, FW-11). */
#include <string.h>

#include "unity.h"

#include "audio.h"
#include "rk/config.h"

#define N RK_MIC_FRAME_SAMPLES
#define FRAME_US ((int64_t)N * 1000000 / RK_MIC_RATE_HZ)

static mic_trig_t t;
static int32_t f[N];
static int64_t now;

void setUp(void)
{
    mic_trig_init(&t);
    now = 0;
}
void tearDown(void) {}

/* a frame of noise with amplitude `noise` (alternating sign), optionally a burst of `amp` from sample `at` */
static bool frame(int32_t noise, int32_t amp, size_t at, int64_t *out)
{
    for (size_t i = 0; i < N; i++) f[i] = (i & 1u) ? noise : -noise;
    if (amp != 0) {
        for (size_t i = at; i < N; i++) f[i] = (i & 1u) ? amp : -amp;
    }
    bool r = mic_trig_frame(&t, f, N, now, out);
    now += FRAME_US;
    return r;
}

static void test_loud_burst_after_quiet_triggers_at_its_onset(void)
{
    int64_t at = -1;
    for (int i = 0; i < 20; i++) TEST_ASSERT_FALSE(frame(1000, 0, 0, &at));
    const int64_t t0 = now;
    TEST_ASSERT_TRUE(frame(1000, RK_MIC_FULL_SCALE, 40, &at));
    TEST_ASSERT_EQUAL_INT64(t0 + 40 * 1000000 / RK_MIC_RATE_HZ, at);
    TEST_ASSERT_EQUAL_UINT32(1, t.triggers);
}

static void test_quiet_never_triggers_and_first_frame_only_learns(void)
{
    int64_t at;
    TEST_ASSERT_FALSE(frame(RK_MIC_FULL_SCALE, 0, 0, &at)); /* even a loud first frame: floor only */
    for (int i = 0; i < 100; i++) TEST_ASSERT_FALSE(frame(2000, 0, 0, &at));
    TEST_ASSERT_EQUAL_UINT32(0, t.triggers);
}

static void test_below_the_absolute_level_never_triggers(void)
{
    int64_t at;
    for (int i = 0; i < 20; i++) frame(10, 0, 0, &at);
    TEST_ASSERT_FALSE(frame(10, RK_MIC_TRIGGER_COUNTS - 1, 0, &at)); /* 100000x the floor, still under -12 dBFS */
}

static void test_noisy_court_needs_ratio_over_floor(void)
{
    int64_t at;
    const int32_t loud_noise = RK_MIC_TRIGGER_COUNTS / 4; /* floor high: level = 8 x floor > absolute level */
    for (int i = 0; i < 100; i++) frame(loud_noise, 0, 0, &at);
    TEST_ASSERT_EQUAL_UINT32((uint32_t)loud_noise, t.floor);
    const int32_t level = loud_noise * RK_MIC_TRIGGER_FLOOR_RATIO;
    TEST_ASSERT_FALSE(frame(loud_noise, level - 1, 0, &at)); /* over the absolute level, under 8x the floor */
    TEST_ASSERT_TRUE(frame(loud_noise, level, 0, &at));
}

static void test_onset_is_the_first_sample_over_the_level(void)
{
    int64_t at;
    for (int i = 0; i < 20; i++) frame(1000, 0, 0, &at);
    for (size_t i = 0; i < N; i++) f[i] = 0;
    f[10] = RK_MIC_TRIGGER_COUNTS - 1; /* under the level: not the onset */
    f[25] = -RK_MIC_TRIGGER_COUNTS;    /* negative counts too */
    f[60] = RK_MIC_FULL_SCALE;         /* the peak comes later */
    TEST_ASSERT_TRUE(mic_trig_frame(&t, f, N, 1000000, &at));
    TEST_ASSERT_EQUAL_INT64(1000000 + 25 * 1000000 / RK_MIC_RATE_HZ, at);
}

static void test_one_trigger_per_hit_then_ready_again(void)
{
    int64_t at;
    for (int i = 0; i < 20; i++) frame(1000, 0, 0, &at);
    TEST_ASSERT_TRUE(frame(1000, RK_MIC_FULL_SCALE, 0, &at));
    int fired = 0;
    const int ring_frames = (int)(RK_MIC_REFRACTORY_MS * 1000 / FRAME_US) - 1; /* string ring-down stays loud */
    for (int i = 0; i < ring_frames; i++) fired += frame(1000, RK_MIC_FULL_SCALE, 0, &at);
    TEST_ASSERT_EQUAL_INT(0, fired);
    for (int i = 0; i < 5; i++) frame(1000, 0, 0, &at);
    TEST_ASSERT_TRUE(frame(1000, RK_MIC_FULL_SCALE, 0, &at));
    TEST_ASSERT_EQUAL_UINT32(2, t.triggers);
}

static void test_loud_frames_do_not_raise_the_floor(void)
{
    int64_t at;
    for (int i = 0; i < 20; i++) frame(1000, 0, 0, &at);
    const uint32_t before = t.floor;
    for (int i = 0; i < 50; i++) frame(1000, RK_MIC_FULL_SCALE, 0, &at);
    TEST_ASSERT_EQUAL_UINT32(before, t.floor);
}

static void test_empty_frame_is_ignored(void)
{
    int64_t at;
    TEST_ASSERT_FALSE(mic_trig_frame(&t, f, 0, 0, &at));
    TEST_ASSERT_EQUAL_UINT32(0, t.frames);
}

static void test_dc_blocker_removes_the_offset_and_keeps_a_burst(void)
{
    static int32_t x[16000];
    mic_dc_t d = { 0 };
    for (int i = 0; i < 16000; i++) x[i] = -1000000 + ((i & 1) ? 300 : -300); /* offset + quiet noise */
    mic_dc_remove(&d, x, 16000);
    TEST_ASSERT_INT32_WITHIN(400, 0, x[0]); /* starts at the first sample: no step */
    TEST_ASSERT_INT32_WITHIN(400, 0, x[15999]);
    /* a hit after a second: passes through at nearly full size */
    int32_t burst[80];
    for (int i = 0; i < 80; i++) burst[i] = -1000000 + ((i & 1) ? 3000000 : -3000000);
    mic_dc_remove(&d, burst, 80);
    TEST_ASSERT_TRUE(burst[1] > 2900000 && burst[0] < -2900000);
    /* and the trigger, fed blocked audio, sees the hit and not the offset */
    mic_trig_init(&t);
    int64_t at;
    for (int k = 0; k < 20; k++) TEST_ASSERT_FALSE(mic_trig_frame(&t, x + k * N, N, k * FRAME_US, &at));
    TEST_ASSERT_TRUE(mic_trig_frame(&t, burst, N, 20 * FRAME_US, &at));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_dc_blocker_removes_the_offset_and_keeps_a_burst);
    RUN_TEST(test_loud_burst_after_quiet_triggers_at_its_onset);
    RUN_TEST(test_quiet_never_triggers_and_first_frame_only_learns);
    RUN_TEST(test_below_the_absolute_level_never_triggers);
    RUN_TEST(test_noisy_court_needs_ratio_over_floor);
    RUN_TEST(test_onset_is_the_first_sample_over_the_level);
    RUN_TEST(test_one_trigger_per_hit_then_ready_again);
    RUN_TEST(test_loud_frames_do_not_raise_the_floor);
    RUN_TEST(test_empty_frame_is_ignored);
    return UNITY_END();
}
