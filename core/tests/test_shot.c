/* Shot analysis (requirement FW-10, firmware task 13): synthetic windows with hand-computed answers. The real
 * recordings (a labelled session, the indoor and court windows) are exercised by replay/c/shots.c and its test. */
#include "unity.h"
#include "rk/config.h"
#include "rk/shot.h"

#include <math.h>
#include <string.h>

#define G RK_STANDARD_GRAVITY
#define I0 RK_WINDOW_PRE_SAMPLES
#define N RK_WINDOW_SAMPLES

void setUp(void) {}
void tearDown(void) {}

static rk_frame_t frame;
static rk_window_t win; /* ~16 KB: static, as on the racket */
static rk_shot_profile_t prof;
static rk_shot_t shot;
static rk_quat_t q_id = { 1, 0, 0, 0 };

static void init(void)
{
    const float identity[9] = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }; /* racket frame = sensor frame in these tests */
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_frame_init(&frame, identity));
    rk_shot_profile_default(&prof);
    memset(&win, 0, sizeof win);
    /* racket still-ish: gravity on the low-g, high-g at 1 g on the face normal */
    for (int k = 0; k < N; k++) {
        win.s[k].az = G;
        win.s[k].hz = G;
    }
}

static void set_gyro(float x, float y, float z, int lo, int hi)
{
    for (int k = lo; k < hi; k++) {
        win.s[k].gx = x;
        win.s[k].gy = y;
        win.s[k].gz = z;
    }
}

static void make_hole(int lo, int hi)
{
    memset(&win.s[lo], 0, (size_t)(hi - lo) * sizeof win.s[0]);
}

static rk_status_t analyze(const rk_quat_t *q)
{
    return rk_shot_analyze(&win, &frame, q, &prof, &shot);
}

static rk_quat_t about_x(float deg)
{
    const float h = deg * 3.14159265f / 360.0f;
    rk_quat_t q = { cosf(h), sinf(h), 0, 0 };
    return q;
}

static rk_quat_t about_y(float deg)
{
    const float h = deg * 3.14159265f / 360.0f;
    rk_quat_t q = { cosf(h), 0, sinf(h), 0 };
    return q;
}

static void test_forehand_and_backhand_follow_the_turn_about_vertical(void)
{
    init();
    set_gyro(0, 0, 8.0f, 0, N); /* racket flat, turning counter-clockwise from above */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_FOREHAND, shot.stroke);
    TEST_ASSERT_FLOAT_WITHIN(0.5f, 160.0f, shot.swing_deg);       /* 349 ms at 8 rad/s */
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 8.0f * RK_SWING_RADIUS_M, shot.swing_speed_mps);
    TEST_ASSERT_FLOAT_WITHIN(1e-5f, 1.0f, shot.vertical_spin);
    set_gyro(0, 0, -8.0f, 0, N);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_BACKHAND, shot.stroke);
    prof.right_handed = false; /* a left-hander turns the other way for the same shot */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_FOREHAND, shot.stroke);
}

static void test_a_short_swing_is_a_volley_whatever_its_direction(void)
{
    init();
    set_gyro(0, 0, 0.2f, 0, N); /* 4 deg in 350 ms */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_VOLLEY, shot.stroke);
    TEST_ASSERT_FLOAT_WITHIN(0.1f, 4.0f, shot.swing_deg);
    set_gyro(0, 0, 3.0f, 0, N); /* 60 deg: no longer a volley */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_FOREHAND, shot.stroke);
}

static void test_racket_pointing_up_while_turning_is_a_serve(void)
{
    init();
    set_gyro(0, 0, 8.0f, 0, N);
    rk_quat_t up = about_y(-90.0f); /* long axis (racket x) maps to world up */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&up));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 1.0f, shot.tip_up);
    TEST_ASSERT_EQUAL_INT(RK_STROKE_SERVE, shot.stroke);
    rk_quat_t down = about_y(90.0f); /* pointing down: the sign does not matter, only its size */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&down));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_SERVE, shot.stroke);
    set_gyro(0, 0, 3.5f, 0, N); /* too slow to call a serve (and 56 deg, so not a volley) */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&up));
    TEST_ASSERT_NOT_EQUAL(RK_STROKE_SERVE, shot.stroke);
}

static void test_a_taught_forehand_sign_decides_from_the_racket_frame(void)
{
    init();
    set_gyro(0, 8.0f, 0, 0, N);
    prof.forehand_sign = 1;
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_FOREHAND, shot.stroke);
    prof.forehand_sign = -1;
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_BACKHAND, shot.stroke);
    /* the forehand face leading while turning clearly the backhand way about the vertical: over the top = serve */
    set_gyro(0, 6.0f, -6.0f, 0, N);
    prof.forehand_sign = 1;
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, -0.7071f, shot.vertical_spin);
    TEST_ASSERT_EQUAL_INT(RK_STROKE_SERVE, shot.stroke);
}

static void test_speeds_angles_and_spin(void)
{
    init();
    set_gyro(0, 0, 8.0f, 0, N);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    const float v = 8.0f * RK_SWING_RADIUS_M;
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, v, shot.swing_speed_mps);
    TEST_ASSERT_FLOAT_WITHIN(1e-3f, (1.0f + RK_SHOT_ACOR_CENTER) * v, shot.ball_speed_mps); /* centred: e = 0.42 */
    TEST_ASSERT_FLOAT_WITHIN(1e-3f, 1.5708f, shot.face_angle_rad);  /* flat-up face: 90 deg open */
    TEST_ASSERT_FLOAT_WITHIN(1e-3f, 0.0f, shot.swing_path_rad);
    TEST_ASSERT_FLOAT_WITHIN(1e-3f, 0.0f, shot.impact_across_m);
    TEST_ASSERT_FLOAT_WITHIN(1e-3f, 0.0f, shot.impact_along_m);
    /* brushing speed along the strings = v; spin = gain v / ball radius, here a downward-leaning stroke: slice */
    TEST_ASSERT_FLOAT_WITHIN(0.5f, RK_SHOT_SPIN_GAIN * v / RK_SHOT_BALL_RADIUS_M, shot.ball_spin_rads);
    TEST_ASSERT_EQUAL_INT(RK_SPIN_SLICE, shot.spin);
    /* low to high: tilt the racket 30 deg about its long axis, so the path climbs */
    rk_quat_t tilt = about_x(30.0f);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&tilt));
    TEST_ASSERT_FLOAT_WITHIN(1e-3f, 0.5236f, shot.swing_path_rad); /* 30 deg, low to high */
    TEST_ASSERT_EQUAL_INT(RK_SPIN_TOPSPIN, shot.spin);
    /* a gentle swing brushes too little to call spin */
    set_gyro(0, 0, 1.0f, 0, N);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_SPIN_FLAT, shot.spin);
}

static void test_swing_radius_scales_speed_and_comes_from_the_profile(void)
{
    init();
    set_gyro(0, 0, 8.0f, 0, N);
    prof.effective_radius_m = 1.0f;
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 8.0f, shot.swing_speed_mps);
    prof.effective_radius_m = 0.0f;
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, analyze(&q_id));
    prof.effective_radius_m = NAN;
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, analyze(&q_id));
}

static void test_rotation_across_the_shaft_only_counts_for_speed(void)
{
    init();
    set_gyro(10.0f, 0, 0, 0, N); /* spinning about the shaft: the head turns in place */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(1e-5f, 0.0f, shot.swing_speed_mps);
    set_gyro(10.0f, 3.0f, 4.0f, 0, N);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 5.0f * RK_SWING_RADIUS_M, shot.swing_speed_mps);
}

static void test_roll_jump_at_contact_moves_the_hit_across_the_face(void)
{
    init();
    set_gyro(0, 6.0f, 0, 0, I0 + 12);     /* before contact */
    set_gyro(-1.65f, 2.0f, 0, I0 + 12, N); /* after: roll jump -1.65, swing-axis jump -4 */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, -1.65f / 4.0f, shot.roll_ratio);
    TEST_ASSERT_FLOAT_WITHIN(1e-5f, 0.4125f * RK_SHOT_LATERAL_GAIN_CM / 100.0f, shot.impact_across_m);
    set_gyro(5.0f, 6.0f, 0, I0 + 12, N);  /* a roll jump the other way, and large: clamped to 12 cm */
    set_gyro(0, 6.0f, 0, 0, I0 + 12);
    set_gyro(30.0f, 5.9f, 0, I0 + 12, N);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(1e-6f, -0.12f, shot.impact_across_m);
}

static void test_frame_ringing_and_handle_kick_place_the_hit_along_the_racket(void)
{
    init();
    set_gyro(0, 6.0f, 0, 0, N);
    for (int k = I0 + 8; k < I0 + 40; k++) win.s[k].hz = G + ((k & 2) ? 40.0f : -40.0f); /* ringing near 250 Hz */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_TRUE(shot.ring_norm > 0.1f);
    /* no handle kick: the deadband shrinks the estimate to 30% */
    const float quiet_kick = fabsf(shot.impact_along_m);
    TEST_ASSERT_TRUE(quiet_kick > 0.0f && quiet_kick <= 0.14f * 0.3f + 1e-6f);
    /* a kick along the face normal during contact gives the sign (hit_sign is -1 for this swing) */
    for (int k = I0 - 1; k < I0 + 5; k++) win.s[k].hz = G + 60.0f;
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_TRUE(fabsf(shot.jolt) >= RK_SHOT_JOLT_DEADBAND);
    const float with_kick_pos = shot.impact_along_m;
    for (int k = I0 - 1; k < I0 + 5; k++) win.s[k].hz = G - 60.0f;
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_TRUE(with_kick_pos * shot.impact_along_m < 0.0f); /* opposite kick, opposite side */
    TEST_ASSERT_TRUE(fabsf(shot.impact_along_m) <= 0.14f);
}

static void test_holes_in_the_turn_are_bridged_like_lost_packets(void)
{
    init();
    set_gyro(0, 0, 8.0f, 0, N);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    const float clean = shot.swing_deg;
    make_hole(I0 - 200, I0 - 180);       /* 20 ms lost inside the 350 ms */
    set_gyro(0, 0, 8.0f, 0, I0 - 200);
    set_gyro(0, 0, 8.0f, I0 - 180, N);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(0.01f, clean, shot.swing_deg);
}

static void test_a_gap_in_the_ringing_samples_costs_only_the_along_estimate(void)
{
    init();
    set_gyro(0, 6.0f, 0, 0, I0 + 12);
    set_gyro(-1.65f, 2.0f, 0, I0 + 12, N);
    for (int k = I0 + 8; k < I0 + 40; k++) win.s[k].hz = G + ((k & 2) ? 40.0f : -40.0f);
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_TRUE(shot.along_valid);
    TEST_ASSERT_TRUE(shot.impact_along_m != 0.0f);
    const float across = shot.impact_across_m;
    const rk_stroke_t stroke = shot.stroke;
    make_hole(I0 + 20, I0 + 22); /* two lost samples in the ringing span */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FALSE(shot.along_valid);
    TEST_ASSERT_EQUAL_FLOAT(0.0f, shot.impact_along_m);
    TEST_ASSERT_EQUAL_FLOAT(across, shot.impact_across_m); /* the rotation-based estimates are untouched */
    TEST_ASSERT_EQUAL_INT(stroke, shot.stroke);
}

static void test_no_real_samples_around_contact_gives_no_answer(void)
{
    init();
    set_gyro(0, 0, 8.0f, 0, N);
    make_hole(I0 - 10, I0 - 2); /* no real samples just before contact */
    TEST_ASSERT_EQUAL_INT(RK_ERR_NO_DATA, analyze(&q_id));
    init();
    set_gyro(0, 0, 8.0f, 0, N);
    make_hole(I0 - 4, I0 - 2); /* two of the eight rotation samples: the mean of the other six is used */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 8.0f * RK_SWING_RADIUS_M, shot.swing_speed_mps);
    TEST_ASSERT_TRUE(shot.along_valid); /* those two are not used by the along estimate */
    init();
    set_gyro(0, 0, 8.0f, 0, N);
    make_hole(I0 + 12, I0 + 30); /* nothing after contact to compare with */
    TEST_ASSERT_EQUAL_INT(RK_ERR_NO_DATA, analyze(&q_id));
}

static void test_bad_input_is_refused(void)
{
    init();
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_shot_analyze(NULL, &frame, &q_id, &prof, &shot));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_shot_analyze(&win, NULL, &q_id, &prof, &shot));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_shot_analyze(&win, &frame, NULL, &prof, &shot));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_shot_analyze(&win, &frame, &q_id, NULL, &shot));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_shot_analyze(&win, &frame, &q_id, &prof, NULL));
    win.s[100].gy = NAN;
    TEST_ASSERT_EQUAL_INT(RK_ERR_DT, analyze(&q_id));
    init();
    rk_quat_t bad = { NAN, 0, 0, 0 };
    TEST_ASSERT_EQUAL_INT(RK_ERR_DT, analyze(&bad));
}

static void test_the_sensor_to_racket_matrix_is_applied(void)
{
    init();
    const float m[9] = RK_DEFAULT_SENSOR_TO_RACKET; /* racket x = -sensor y, racket y = -sensor x, racket z = -sensor z */
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_frame_init(&frame, m));
    set_gyro(0, 0, 0, 0, N);
    for (int k = 0; k < N; k++) win.s[k].gz = -8.0f; /* sensor -z is racket +z: the forehand turn of the first test */
    TEST_ASSERT_EQUAL_INT(RK_OK, analyze(&q_id));
    TEST_ASSERT_EQUAL_INT(RK_STROKE_FOREHAND, shot.stroke);
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 8.0f * RK_SWING_RADIUS_M, shot.swing_speed_mps);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_forehand_and_backhand_follow_the_turn_about_vertical);
    RUN_TEST(test_a_short_swing_is_a_volley_whatever_its_direction);
    RUN_TEST(test_racket_pointing_up_while_turning_is_a_serve);
    RUN_TEST(test_a_taught_forehand_sign_decides_from_the_racket_frame);
    RUN_TEST(test_speeds_angles_and_spin);
    RUN_TEST(test_swing_radius_scales_speed_and_comes_from_the_profile);
    RUN_TEST(test_rotation_across_the_shaft_only_counts_for_speed);
    RUN_TEST(test_roll_jump_at_contact_moves_the_hit_across_the_face);
    RUN_TEST(test_frame_ringing_and_handle_kick_place_the_hit_along_the_racket);
    RUN_TEST(test_holes_in_the_turn_are_bridged_like_lost_packets);
    RUN_TEST(test_a_gap_in_the_ringing_samples_costs_only_the_along_estimate);
    RUN_TEST(test_no_real_samples_around_contact_gives_no_answer);
    RUN_TEST(test_bad_input_is_refused);
    RUN_TEST(test_the_sensor_to_racket_matrix_is_applied);
    return UNITY_END();
}
