/* Deterministic sin/cos (ADR 0006): accuracy against the platform's double-precision libm (test-only use). */
#include "unity.h"
#include "../src/fmath.h"

#include <math.h>

void setUp(void) {}
void tearDown(void) {}

static void test_accuracy_over_minus_pi_to_pi(void)
{
    double worst = 0.0;
    for (int i = -100000; i <= 100000; i++) {
        float x = (float)i * 3.14159265f / 100000.0f;
        float s, c;
        rk_sincosf(x, &s, &c);
        double es = fabs((double)s - sin((double)x)), ec = fabs((double)c - cos((double)x));
        if (es > worst) worst = es;
        if (ec > worst) worst = ec;
    }
    TEST_ASSERT_TRUE(worst < 2e-7);
}

static void test_large_arguments_are_reduced(void)
{
    const float xs[] = { 7.0f, -7.0f, 20.0f, -100.5f };
    for (unsigned i = 0; i < sizeof xs / sizeof xs[0]; i++) {
        float s, c;
        rk_sincosf(xs[i], &s, &c);
        TEST_ASSERT_FLOAT_WITHIN(2e-5f, (float)sin((double)xs[i]), s);
        TEST_ASSERT_FLOAT_WITHIN(2e-5f, (float)cos((double)xs[i]), c);
    }
}

static void test_exact_points(void)
{
    float s, c;
    rk_sincosf(0.0f, &s, &c);
    TEST_ASSERT_EQUAL_FLOAT(0.0f, s);
    TEST_ASSERT_EQUAL_FLOAT(1.0f, c);
}

static void test_asinf_accuracy_and_edges(void)
{
    double worst = 0.0;
    for (int i = -200000; i <= 200000; i++) {
        const float x = (float)i / 200000.0f;
        const double e = fabs((double)rk_asinf(x) - asin((double)x));
        if (e > worst) worst = e;
    }
    TEST_ASSERT_TRUE_MESSAGE(worst < 3e-7, "asin error");
    TEST_ASSERT_EQUAL_FLOAT(0.0f, rk_asinf(0.0f));
    TEST_ASSERT_FLOAT_WITHIN(3e-7f, 1.57079633f, rk_asinf(1.0f));
    TEST_ASSERT_FLOAT_WITHIN(3e-7f, -1.57079633f, rk_asinf(-1.0f));
    TEST_ASSERT_FLOAT_WITHIN(3e-7f, 1.57079633f, rk_asinf(1.0000001f)); /* rounding error past 1 is clamped */
    TEST_ASSERT_FLOAT_WITHIN(3e-7f, -1.57079633f, rk_asinf(-3.0f));
    TEST_ASSERT_TRUE(rk_asinf(NAN) != rk_asinf(NAN)); /* NaN stays NaN */
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_accuracy_over_minus_pi_to_pi);
    RUN_TEST(test_large_arguments_are_reduced);
    RUN_TEST(test_exact_points);
    RUN_TEST(test_asinf_accuracy_and_edges);
    return UNITY_END();
}
