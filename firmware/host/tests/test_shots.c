/* Firmware task 17 (shot path): window -> ShotSummary + backlog payload, with honest fields (FW-10, FW-11). */
#include <string.h>

#include "unity.h"

#include "rk/config.h"
#include "rk/window.h"
#include "shots.h"

void setUp(void) {}
void tearDown(void) {}

static pipe_window_t counts;
static uint8_t payload[BACKLOG_MAX_PAYLOAD];
static const rk_scales_t SC = { 0.0047f, 0.0012f, 0.1f };

static pipe_window_info_t info(void)
{
    pipe_window_info_t w = { .impact = { .sample_index = 1000, .detector = RK_DETECTOR_HIGHG_JUMP, .jump_mps2 = 150.0f },
                             .first_index = 1000 - RK_WINDOW_PRE_SAMPLES, .missing = 0,
                             .saturation = RK_SAT_GYRO, .slot = 0, .shot_status = RK_ERR_NO_DATA };
    return w;
}

static tb_shot_summary_t unpack(int len)
{
    TEST_ASSERT_TRUE(len > 2);
    const size_t slen = (size_t)payload[0] | ((size_t)payload[1] << 8);
    tb_shot_summary_t s;
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_shot_summary_decode(&s, payload + 2, slen));
    TEST_ASSERT_EQUAL_INT(2 + (int)slen + 12 + RK_WINDOW_SAMPLES * 9 * 2, len);
    return s;
}

static void test_summary_states_what_the_racket_knows(void)
{
    const pipe_window_info_t w = info();
    const shots_ctx_t ctx = { .shot_id = link_shot_id(7, 3), .impact_uptime_ms = 12345, .config_crc = 0xC0FFEE,
                              .compute_us = 812 };
    const int len = shots_pack(&w, &counts, &SC, &ctx, NULL, payload, sizeof payload);
    const tb_shot_summary_t s = unpack(len);
    TEST_ASSERT_EQUAL_HEX32((7u << 16) | 3u, s.shot_id);
    TEST_ASSERT_EQUAL_INT(TB_SHOT_SUMMARY_TIME_BOOT_RELATIVE, s.time.tag);
    TEST_ASSERT_EQUAL_UINT32(12345, s.time.as.boot_relative.uptime_ms);
    TEST_ASSERT_EQUAL_INT(TB_DETECTOR_HIGHG_JUMP, s.detector);
    TEST_ASSERT_EQUAL_INT(TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE, s.analysis.tag); /* never invented */
    TEST_ASSERT_EQUAL_INT(TB_SHOT_SUMMARY_SWEET_NOT_AVAILABLE, s.sweet.tag);
    TEST_ASSERT_FALSE(s.accel_saturated);
    TEST_ASSERT_TRUE(s.gyro_saturated);
    TEST_ASSERT_FALSE(s.highg_saturated);
    TEST_ASSERT_EQUAL_UINT16(RK_SAMPLE_RATE_HZ, s.sample_rate);
    TEST_ASSERT_EQUAL_UINT16(RK_WINDOW_SAMPLES, s.window_samples);
    TEST_ASSERT_EQUAL_UINT16(RK_WINDOW_PRE_SAMPLES, s.impact_index);
    TEST_ASSERT_EQUAL_UINT8(LINK_CHUNKS, s.window_chunks);
    TEST_ASSERT_FALSE(s.window_gap);
    TEST_ASSERT_EQUAL_HEX32(0xC0FFEE, s.config_crc);
    TEST_ASSERT_EQUAL_UINT32(812, s.compute_us);
}

static void test_counts_and_scales_travel_unchanged(void)
{
    for (int k = 0; k < RK_WINDOW_SAMPLES; k++)
        for (int c = 0; c < 9; c++) counts.counts[k][c] = (int16_t)(k * 9 + c - 2000);
    const pipe_window_info_t w = info();
    const shots_ctx_t ctx = { .shot_id = 1 };
    const int len = shots_pack(&w, &counts, &SC, &ctx, NULL, payload, sizeof payload);
    const size_t slen = (size_t)payload[0] | ((size_t)payload[1] << 8);
    const uint8_t *p = payload + 2 + slen;
    float a;
    memcpy(&a, p, 4); /* little-endian f32 on both host and racket */
    TEST_ASSERT_EQUAL_FLOAT(SC.accel_mps2_per_count, a);
    p += 12;
    for (int k = 0; k < RK_WINDOW_SAMPLES; k += 97) {
        const int16_t v = (int16_t)(uint16_t)(p[(k * 9 + 4) * 2] | (p[(k * 9 + 4) * 2 + 1] << 8));
        TEST_ASSERT_EQUAL_INT16(counts.counts[k][4], v);
    }
    TEST_ASSERT_TRUE(len > 0);
}

static void test_wall_clock_after_set_time_also_for_earlier_hits(void)
{
    shots_clock_t clk = { 0 };
    shots_clock_set(&clk, 1762900000000ull, 50000);
    const pipe_window_info_t w = info();
    shots_ctx_t ctx = { .shot_id = 2, .impact_uptime_ms = 51234 };
    tb_shot_summary_t s;
    shots_make_summary(&w, &ctx, &clk, &s);
    TEST_ASSERT_EQUAL_INT(TB_SHOT_SUMMARY_TIME_WALL_CLOCK, s.time.tag);
    TEST_ASSERT_TRUE(s.time.as.wall_clock.unix_ms == 1762900001234ull);
    ctx.impact_uptime_ms = 49000; /* a backlog hit from before SetTime arrived */
    shots_make_summary(&w, &ctx, &clk, &s);
    TEST_ASSERT_TRUE(s.time.as.wall_clock.unix_ms == 1762899999000ull);
}

static void test_mic_detector_gap_and_clipping_flags(void)
{
    pipe_window_info_t w = info();
    w.impact.detector = RK_DETECTOR_MIC_CONFIRMED;
    w.missing = 3;
    w.saturation = RK_SAT_ACCEL | RK_SAT_HIGHG;
    const shots_ctx_t ctx = { .shot_id = 4, .mic_clipped = true };
    tb_shot_summary_t s;
    shots_make_summary(&w, &ctx, NULL, &s);
    TEST_ASSERT_EQUAL_INT(TB_DETECTOR_MIC_CONFIRMED, s.detector);
    TEST_ASSERT_TRUE(s.window_gap);
    TEST_ASSERT_TRUE(s.accel_saturated);
    TEST_ASSERT_TRUE(s.highg_saturated);
    TEST_ASSERT_FALSE(s.gyro_saturated);
    TEST_ASSERT_TRUE(s.mic_clipped);
}

static void test_core_analysis_goes_into_the_summary_and_a_failed_one_stays_not_available(void)
{
    pipe_window_info_t w = info();
    w.shot_status = RK_OK;
    w.shot = (rk_shot_t){ .stroke = RK_STROKE_BACKHAND, .spin = RK_SPIN_TOPSPIN, .swing_speed_mps = 21.34f,
                          .ball_speed_mps = 30.0f, .ball_spin_rads = 250.5f, .face_angle_rad = -0.1234f,
                          .swing_path_rad = 0.25f, .impact_along_m = 0.031f, .impact_across_m = -0.012f,
                          .along_valid = true };
    const shots_ctx_t ctx = { .shot_id = 9 };
    tb_shot_summary_t s;
    shots_make_summary(&w, &ctx, NULL, &s);
    TEST_ASSERT_EQUAL_INT(TB_SHOT_SUMMARY_ANALYSIS_AVAILABLE, s.analysis.tag);
    TEST_ASSERT_EQUAL_INT(TB_STROKE_TYPE_BACKHAND, s.analysis.as.available.stroke);
    TEST_ASSERT_EQUAL_INT(TB_SPIN_TYPE_TOPSPIN, s.analysis.as.available.spin_type);
    TEST_ASSERT_FLOAT_WITHIN(0.005f, 21.34f, tb_shot_summary_analysis_available_swing_speed_si(&s));
    TEST_ASSERT_FLOAT_WITHIN(0.05f, 250.5f, tb_shot_summary_analysis_available_ball_spin_si(&s));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, -0.1234f, tb_shot_summary_analysis_available_face_angle_si(&s));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 0.031f, tb_shot_summary_analysis_available_impact_along_si(&s));
    w.shot.along_valid = false; /* a gap hid the along-racket samples: 0, not a guess */
    shots_make_summary(&w, &ctx, NULL, &s);
    TEST_ASSERT_EQUAL_FLOAT(0.0f, tb_shot_summary_analysis_available_impact_along_si(&s));
    w.shot.ball_speed_mps = 400.0f; /* does not fit the field: the whole analysis is withheld, never clipped */
    shots_make_summary(&w, &ctx, NULL, &s);
    TEST_ASSERT_EQUAL_INT(TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE, s.analysis.tag);
    w.shot_status = RK_ERR_NO_DATA;
    w.shot.ball_speed_mps = 30.0f;
    shots_make_summary(&w, &ctx, NULL, &s);
    TEST_ASSERT_EQUAL_INT(TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE, s.analysis.tag);
}

static void test_window_without_counts_is_not_packed(void)
{
    pipe_window_info_t w = info();
    w.slot = PIPE_NO_SLOT;
    const shots_ctx_t ctx = { .shot_id = 5 };
    TEST_ASSERT_EQUAL_INT(-1, shots_pack(&w, &counts, &SC, &ctx, NULL, payload, sizeof payload));
    w.slot = 0;
    TEST_ASSERT_EQUAL_INT(-1, shots_pack(&w, &counts, &SC, &ctx, NULL, payload, 100)); /* too small */
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_summary_states_what_the_racket_knows);
    RUN_TEST(test_counts_and_scales_travel_unchanged);
    RUN_TEST(test_wall_clock_after_set_time_also_for_earlier_hits);
    RUN_TEST(test_mic_detector_gap_and_clipping_flags);
    RUN_TEST(test_core_analysis_goes_into_the_summary_and_a_failed_one_stays_not_available);
    RUN_TEST(test_window_without_counts_is_not_packed);
    return UNITY_END();
}
