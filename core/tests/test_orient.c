/* Orientation filter (requirement C-5), synthetic inputs. Real-fixture checks come with core task 12. */
#include "unity.h"
#include "rk/config.h"
#include "rk/orient.h"

#include <math.h>

void setUp(void) {}
void tearDown(void) {}

#define G RK_STANDARD_GRAVITY
#define DT 0.001f

static float norm4(rk_quat_t q) { return sqrtf(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z); }

static float angle_deg(const float a[3], const float b[3])
{
    float d = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    float na = sqrtf(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]), nb = sqrtf(b[0] * b[0] + b[1] * b[1] + b[2] * b[2]);
    float c = d / (na * nb);
    if (c > 1.0f) c = 1.0f;
    if (c < -1.0f) c = -1.0f;
    return acosf(c) * 57.29578f;
}

static void test_first_sample_starts_from_gravity(void)
{
    rk_orient_t o;
    rk_orient_init(&o);
    const float a[3] = { 0, G * 0.5f, G * 0.8660254f }, w[3] = { 0, 0, 0 };
    TEST_ASSERT_EQUAL_INT(RK_ORIENT_RESTARTED, rk_orient_update(&o, a, w, DT));
    float up[3];
    rk_orient_up(&o, up);
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 0.0f, angle_deg(up, a));
}

static void test_static_gravity_converges_from_a_wrong_start(void)
{
    rk_orient_t o;
    rk_orient_init(&o);
    const float flat[3] = { 0, 0, G }, zero[3] = { 0, 0, 0 };
    rk_orient_update(&o, flat, zero, DT);
    /* racket now tilted 60 deg about x, gyro silent: only gravity can fix the estimate */
    const float tilted[3] = { 0, G * 0.8660254f, G * 0.5f };
    for (int i = 0; i < 5000; i++) {
        TEST_ASSERT_EQUAL_INT(RK_OK, rk_orient_update(&o, tilted, zero, DT));
    }
    float up[3];
    rk_orient_up(&o, up);
    TEST_ASSERT_TRUE(angle_deg(up, tilted) < 0.5f);
    TEST_ASSERT_FLOAT_WITHIN(1e-5f, 1.0f, norm4(o.q));
}

static void spin(float rate, int axis, int steps, rk_orient_t *o)
{
    /* body spins about racket `axis`; accel = gravity reaction, rotated consistently into the body */
    for (int i = 1; i <= steps; i++) {
        float th = rate * DT * (float)i;
        float a[3] = { 0, 0, G };
        if (axis == 0) { a[1] = G * sinf(th); a[2] = G * cosf(th); }
        float w[3] = { 0, 0, 0 };
        w[axis] = rate;
        TEST_ASSERT_EQUAL_INT(RK_OK, rk_orient_update(o, a, w, DT));
    }
}

static void test_constant_yaw_rotation_integrates_exactly(void)
{
    rk_orient_t o;
    rk_orient_init(&o);
    const float flat[3] = { 0, 0, G }, zero[3] = { 0, 0, 0 };
    rk_orient_update(&o, flat, zero, DT);
    spin(10.0f, 2, 1000, &o); /* 10 rad/s about z for 1 s */
    /* expected q = (cos 5, 0, 0, sin 5), sign-normalised to w >= 0 */
    float w = cosf(5.0f), z = sinf(5.0f);
    if (w < 0) { w = -w; z = -z; }
    TEST_ASSERT_FLOAT_WITHIN(2e-3f, w, o.q.w);
    TEST_ASSERT_FLOAT_WITHIN(2e-3f, z, o.q.z);
    TEST_ASSERT_FLOAT_WITHIN(1e-5f, 1.0f, norm4(o.q));
}

static void test_fast_roll_at_40_rad_s_tracks_gravity(void)
{
    rk_orient_t o;
    rk_orient_init(&o);
    const float flat[3] = { 0, 0, G }, zero[3] = { 0, 0, 0 };
    rk_orient_update(&o, flat, zero, DT);
    spin(40.0f, 0, 250, &o); /* ~2300 dps about x for 0.25 s = 10 rad */
    float up[3];
    rk_orient_up(&o, up);
    const float expect[3] = { 0, sinf(10.0f), cosf(10.0f) };
    /* before the predict-then-correct fix this was 0.9 deg and growing with every turn */
    TEST_ASSERT_TRUE(angle_deg(up, expect) < 0.05f);
}

static void test_swing_acceleration_is_ignored(void)
{
    rk_orient_t o;
    rk_orient_init(&o);
    const float flat[3] = { 0, 0, G }, zero[3] = { 0, 0, 0 };
    rk_orient_update(&o, flat, zero, DT);
    const float swing[3] = { 4 * G, 3 * G, 0 }; /* 5 g of centripetal load, not gravity */
    for (int i = 0; i < 500; i++) {
        rk_orient_update(&o, swing, zero, DT);
    }
    float up[3];
    rk_orient_up(&o, up);
    TEST_ASSERT_TRUE(angle_deg(up, flat) < 0.01f);
}

static void test_bad_steps(void)
{
    rk_orient_t o;
    rk_orient_init(&o);
    const float flat[3] = { 0, 0, G }, tilted[3] = { G, 0, 0 }, zero[3] = { 0, 0, 0 };
    const float nan3[3] = { NAN, 0, 0 };
    rk_orient_update(&o, flat, zero, DT);
    rk_quat_t before = o.q;
    TEST_ASSERT_EQUAL_INT(RK_ERR_DT, rk_orient_update(&o, flat, zero, 0.0f));
    TEST_ASSERT_EQUAL_INT(RK_ERR_DT, rk_orient_update(&o, flat, zero, -DT));
    TEST_ASSERT_EQUAL_INT(RK_ERR_DT, rk_orient_update(&o, flat, zero, NAN));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_orient_update(&o, nan3, zero, DT));
    TEST_ASSERT_EQUAL_FLOAT(before.w, o.q.w);
    /* a 100 ms gap restarts from gravity instead of integrating a stale rate */
    TEST_ASSERT_EQUAL_INT(RK_ORIENT_RESTARTED, rk_orient_update(&o, tilted, zero, 0.1f));
    float up[3];
    rk_orient_up(&o, up);
    TEST_ASSERT_TRUE(angle_deg(up, tilted) < 0.01f);
}

static void test_upside_down_start(void)
{
    rk_orient_t o;
    rk_orient_init(&o);
    const float down[3] = { 0, 0, -G }, zero[3] = { 0, 0, 0 };
    rk_orient_update(&o, down, zero, DT);
    float up[3];
    rk_orient_up(&o, up);
    TEST_ASSERT_TRUE(angle_deg(up, down) < 0.01f);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_first_sample_starts_from_gravity);
    RUN_TEST(test_static_gravity_converges_from_a_wrong_start);
    RUN_TEST(test_constant_yaw_rotation_integrates_exactly);
    RUN_TEST(test_fast_roll_at_40_rad_s_tracks_gravity);
    RUN_TEST(test_swing_acceleration_is_ignored);
    RUN_TEST(test_bad_steps);
    RUN_TEST(test_upside_down_start);
    return UNITY_END();
}
