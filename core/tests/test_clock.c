/* Capture task 4 (CAP-17): the racket-to-phone clock fit. Data is generated from a known line plus a delivery delay
 * that is never negative, so the answer is known: the line, shifted by the shortest delay. */
#include "unity.h"

#include <math.h>
#include <string.h>

#include "rk/clock.h"

/* this Unity build has no double asserts */
#define NEAR(tol, want, got) TEST_ASSERT_TRUE_MESSAGE(fabs((double)(want) - (double)(got)) <= (double)(tol), #got " is not within " #tol " of " #want)

#define MAXP 20000u
#define H0_NS 5000000000000LL /* phone clock when the racket booted: 5000 s */

static rk_clock_point_t pts[MAXP];
static rk_clock_point_t scratch[512];
static uint32_t rng_state;

static double urand(void) /* [0,1) */
{
    rng_state = rng_state * 1664525u + 1013904223u;
    return (double)(rng_state >> 8) / 16777216.0;
}

/* `seconds` of Pose packets at 30 Hz. host = H0 + (1 + drift) * uptime + delay, delay = base + heavy tail (>= base). */
static uint32_t make(double seconds, double drift_ppm, double base_s, double tail_s, uint32_t seed)
{
    rng_state = seed;
    uint32_t n = 0;
    for (uint32_t u = 1000; (double)(u - 1000u) / 1000.0 < seconds && n < MAXP; u += 33u, n++) {
        const double r = urand();
        const double delay = base_s + tail_s * r * r * r * r;
        pts[n].uptime_ms = u;
        pts[n].host_ns = H0_NS + (int64_t)((double)u * 1e6 * (1.0 + drift_ppm * 1e-6)) + (int64_t)(delay * 1e9);
    }
    return n;
}

void setUp(void) {}
void tearDown(void) {}

static void test_a_known_line_is_recovered_within_the_shortest_delay(void)
{
    const double base = 0.004, drift_ppm = 37.0;
    const uint32_t n = make(300.0, drift_ppm, base, 0.030, 1);
    rk_clock_fit_t f;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_clock_fit(pts, n, scratch, 512, &f));
    TEST_ASSERT_EQUAL_INT(RK_CLOCK_OK, f.status);
    NEAR(2.0, drift_ppm, f.drift_ppm);
    for (uint32_t u = 1000; u <= 300000u; u += 49999u) { /* anywhere on the line: truth + the shortest delay */
        const double truth = (double)H0_NS + (double)u * 1e6 * (1.0 + drift_ppm * 1e-6) + base * 1e9;
        NEAR(150000.0, truth, (double)rk_clock_host_ns(&f, u)); /* 0.15 ms in ns */
    }
}

static void test_drift_is_found_for_any_sign_and_size_up_to_100_ppm(void)
{
    const double drifts[] = { -100.0, -23.0, 0.0, 5.0, 61.0, 100.0 };
    for (uint32_t i = 0; i < 6; i++) {
        const uint32_t n = make(240.0, drifts[i], 0.003, 0.020, 10u + i);
        rk_clock_fit_t f;
        TEST_ASSERT_EQUAL_INT(RK_OK, rk_clock_fit(pts, n, scratch, 512, &f));
        NEAR(3.0, drifts[i], f.drift_ppm);
    }
}

static void test_a_burst_of_slow_packets_does_not_move_the_line(void)
{
    uint32_t n = make(300.0, 20.0, 0.004, 0.010, 3);
    rk_clock_fit_t clean, hit;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_clock_fit(pts, n, scratch, 512, &clean));
    for (uint32_t i = 3000; i < 3400; i++) pts[i].host_ns += 150000000LL; /* 12 s with a 150 ms delay on every packet */
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_clock_fit(pts, n, scratch, 512, &hit));
    NEAR(1.0, clean.drift_ppm, hit.drift_ppm);
    NEAR(300000.0, (double)rk_clock_host_ns(&clean, 200000u), (double)rk_clock_host_ns(&hit, 200000u));
}

static void test_data_that_is_too_short_or_too_sparse_gives_no_offset(void)
{
    rk_clock_fit_t f;
    uint32_t n = make(30.0, 10.0, 0.004, 0.010, 4); /* 30 s: shorter than RK_CLOCK_MIN_SPAN_S */
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_READY, rk_clock_fit(pts, n, scratch, 512, &f));
    TEST_ASSERT_EQUAL_INT(RK_CLOCK_FAILED, f.status);
    TEST_ASSERT_TRUE(f.rate == 0.0);
    n = make(300.0, 10.0, 0.004, 0.010, 4);
    for (uint32_t i = 0; i < 5; i++) pts[i] = pts[i * 2000u]; /* five packets over the whole time: 5 bins, not 20 */
    TEST_ASSERT_EQUAL_INT(RK_ERR_NOT_READY, rk_clock_fit(pts, 5, scratch, 512, &f));
    (void)n;
}

static void test_a_clock_that_jumps_is_refused_not_averaged(void)
{
    const uint32_t n = make(300.0, 10.0, 0.004, 0.010, 5);
    for (uint32_t i = n / 2u; i < n; i++) pts[i].host_ns += 80000000LL; /* the phone clock stepped 80 ms */
    rk_clock_fit_t f;
    TEST_ASSERT_EQUAL_INT(RK_ERR_NO_DATA, rk_clock_fit(pts, n, scratch, 512, &f));
    TEST_ASSERT_EQUAL_INT(RK_CLOCK_FAILED, f.status);
}

static void test_bad_arguments_and_a_reboot_are_refused(void)
{
    rk_clock_fit_t f;
    const uint32_t n = make(120.0, 10.0, 0.004, 0.010, 6);
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_clock_fit(NULL, n, scratch, 512, &f));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_clock_fit(pts, n, NULL, 512, &f));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_clock_fit(pts, n, scratch, 5, &f));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_clock_fit(pts, 1, scratch, 512, &f));
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_clock_fit(pts, n, scratch, 512, NULL));
    pts[n / 2u].uptime_ms = 500; /* uptime went backwards: the racket rebooted */
    TEST_ASSERT_EQUAL_INT(RK_ERR_ARG, rk_clock_fit(pts, n, scratch, 512, &f));
}

static void test_a_small_scratch_widens_the_bins_and_still_fits(void)
{
    const uint32_t n = make(600.0, 42.0, 0.004, 0.020, 7);
    rk_clock_fit_t f;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_clock_fit(pts, n, scratch, 40, &f)); /* 40 bins of 15 s instead of 300 of 2 s */
    NEAR(3.0, 42.0, f.drift_ppm);
}

/* The same integer-only data and the same exact bits as core/bindings/python/tests/test_clock.py and the Swift test:
 * C, Python and Swift run one implementation (CAP-21). */
static uint64_t bits_of(double d)
{
    uint64_t b;
    memcpy(&b, &d, sizeof b);
    return b;
}

static void test_the_golden_fit_has_the_same_bits_as_the_python_and_swift_tests(void)
{
    uint32_t st = 12345u, u = 1000u, n = 0;
    while (u - 1000u < 300000u) {
        st = st * 1664525u + 1013904223u;
        const uint64_t r16 = st >> 16;
        const uint64_t q = (r16 * r16) >> 16;
        const uint64_t q2 = (q * q) >> 16;
        pts[n].uptime_ms = u;
        pts[n].host_ns = H0_NS + (int64_t)u * 1000000 + (int64_t)u * 37 + 4000000 + (int64_t)(q2 * 458u);
        n++;
        u += 33u;
    }
    rk_clock_fit_t f;
    TEST_ASSERT_EQUAL_INT(RK_OK, rk_clock_fit(pts, n, scratch, 512, &f));
    TEST_ASSERT_EQUAL_UINT32(9091, n);
    TEST_ASSERT_EQUAL_UINT32(1000, f.ref_uptime_ms);
    TEST_ASSERT_TRUE(f.ref_host_ns == 5001004038680LL);
    TEST_ASSERT_EQUAL_UINT32(147, f.points_used);
    TEST_ASSERT_EQUAL_INT(RK_CLOCK_OK, f.status);
    TEST_ASSERT_TRUE(bits_of(f.rate) == 0x3ff00026cc4d27c2ULL);
    TEST_ASSERT_TRUE(bits_of(f.drift_ppm) == 0x40428017225f3fa4ULL);
    TEST_ASSERT_TRUE(bits_of(f.residual_rms_s) == 0x3ec8915980000000ULL);
    TEST_ASSERT_TRUE(rk_clock_host_ns(&f, 301000u) == 5301015138892LL);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_a_known_line_is_recovered_within_the_shortest_delay);
    RUN_TEST(test_drift_is_found_for_any_sign_and_size_up_to_100_ppm);
    RUN_TEST(test_a_burst_of_slow_packets_does_not_move_the_line);
    RUN_TEST(test_data_that_is_too_short_or_too_sparse_gives_no_offset);
    RUN_TEST(test_a_clock_that_jumps_is_refused_not_averaged);
    RUN_TEST(test_bad_arguments_and_a_reboot_are_refused);
    RUN_TEST(test_a_small_scratch_widens_the_bins_and_still_fits);
    RUN_TEST(test_the_golden_fit_has_the_same_bits_as_the_python_and_swift_tests);
    return UNITY_END();
}
