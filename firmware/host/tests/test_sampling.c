/* Firmware task 11: FIFO words -> samples -> ring, with indices and gap counts (FW-8, FW-9). */
#include <string.h>

#include "unity.h"

#include "sampling.h"

static ringbuf_t ring;
static ring_sample_t store[64];
static sampling_t smp;
static const rk_scales_t SC = { 0.5f, 0.25f, 2.0f };
static lsm_fifo_word_t w[256];
static size_t nw;

void setUp(void)
{
    ringbuf_init(&ring, store, sizeof store[0], 64);
    sampling_init(&smp, &ring, &SC);
    nw = 0;
}
void tearDown(void) {}

static void add(uint8_t sensor, uint8_t cnt, int16_t x, int16_t y, int16_t z)
{
    lsm_fifo_word_t *p = &w[nw++];
    p->tag = (uint8_t)((sensor << 3) | ((cnt & 3u) << 1));
    const int16_t v[3] = { x, y, z };
    for (int i = 0; i < 3; i++) {
        p->d[2 * i] = (uint8_t)((uint16_t)v[i] & 0xFFu);
        p->d[2 * i + 1] = (uint8_t)((uint16_t)v[i] >> 8);
    }
}

/* slot k carries values derived from k so each sample can be recognised */
static void slot(uint32_t k, uint8_t which)
{
    const int16_t b = (int16_t)(k * 10);
    if (which & 1u) add(LSM_TAG_GYRO, (uint8_t)k, b + 3, b + 4, (int16_t)-(b + 5));
    if (which & 2u) add(LSM_TAG_ACCEL, (uint8_t)k, b, b + 1, (int16_t)-(b + 2));
    if (which & 4u) add(LSM_TAG_HIGHG, (uint8_t)k, b + 6, b + 7, (int16_t)-(b + 8));
}

static void feed(bool overrun, uint32_t now)
{
    sampling_feed(&smp, w, nw, nw, overrun, now); /* the read emptied the FIFO */
    nw = 0;
}

/* a read that left words behind: the FIFO held `level` words, the read returned the oldest nw */
static void feed_level(size_t level, bool overrun, uint32_t now)
{
    sampling_feed(&smp, w, nw, level, overrun, now);
    nw = 0;
}

/* pops the next sample and checks it is slot k's data at index idx */
static void expect(uint32_t idx, uint32_t k)
{
    ring_sample_t r;
    TEST_ASSERT_TRUE_MESSAGE(ringbuf_pop(&ring, &r), "a sample was expected");
    TEST_ASSERT_EQUAL_UINT32(idx, r.index);
    const float b = (float)(k * 10);
    TEST_ASSERT_EQUAL_FLOAT(b * 0.5f, r.s.ax);
    TEST_ASSERT_EQUAL_FLOAT(-(b + 2) * 0.5f, r.s.az);
    TEST_ASSERT_EQUAL_FLOAT((b + 3) * 0.25f, r.s.gx);
    TEST_ASSERT_EQUAL_FLOAT(-(b + 5) * 0.25f, r.s.gz);
    TEST_ASSERT_EQUAL_FLOAT((b + 6) * 2.0f, r.s.hx);
    TEST_ASSERT_EQUAL_FLOAT(-(b + 8) * 2.0f, r.s.hz);
}

static void test_clean_stream_gives_consecutive_indices(void)
{
    for (uint32_t k = 0; k < 10; k++) slot(k, 7);
    feed(false, 0);
    for (uint32_t k = 0; k < 10; k++) expect(k, k);
    TEST_ASSERT_EQUAL_UINT32(10, smp.stats.samples);
    TEST_ASSERT_EQUAL_UINT32(0, smp.stats.gap_samples);
    TEST_ASSERT_EQUAL_UINT32(10, sampling_next_index(&smp));
}

static void test_sensor_order_inside_a_slot_does_not_matter(void)
{
    add(LSM_TAG_HIGHG, 0, 6, 7, -8);
    add(LSM_TAG_ACCEL, 0, 0, 1, -2);
    add(LSM_TAG_GYRO, 0, 3, 4, -5);
    feed(false, 0);
    expect(0, 0);
}

static void test_slot_split_across_two_reads(void)
{
    slot(0, 1);
    feed(false, 0);
    TEST_ASSERT_EQUAL_UINT32(0, ringbuf_count(&ring));
    slot(0, 6);
    feed(false, 0);
    expect(0, 0);
}

static void test_partial_slot_is_a_counted_gap(void)
{
    slot(0, 7);
    slot(1, 7);
    slot(2, 5); /* accel word missing */
    slot(3, 7);
    feed(false, 0);
    expect(0, 0);
    expect(1, 1);
    expect(3, 3);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.partial);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.gap_samples);
}

static void test_lost_slots_from_the_counter_jump(void)
{
    slot(0, 7);
    slot(2, 7); /* slot 1 never arrived */
    feed(false, 0);
    expect(0, 0);
    expect(2, 2);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.gap_samples);
    TEST_ASSERT_EQUAL_UINT32(0, smp.stats.partial);
}

static void test_repeated_counter_means_four_slots_on(void)
{
    slot(1, 7);
    slot(5, 7); /* same TAG_CNT (5 & 3 == 1): slots 2, 3, 4 lost */
    feed(false, 0);
    expect(0, 1);
    expect(4, 5);
    TEST_ASSERT_EQUAL_UINT32(3, smp.stats.gap_samples);
}

static void test_other_words_are_ignored_and_counted(void)
{
    slot(0, 3);
    add(0x04, 0, 1, 2, 3); /* timestamp */
    add(0x05, 0, 0, 0, 0); /* CFG_Change */
    slot(0, 4);
    feed(false, 0);
    expect(0, 0);
    TEST_ASSERT_EQUAL_UINT32(2, smp.stats.other_words);
}

static void test_overrun_places_the_batch_by_the_clock(void)
{
    for (uint32_t k = 0; k < 5; k++) slot(k, 7);
    feed(false, 4);
    slot(1, 2); /* half a slot left over before the overrun */
    feed(false, 5);
    /* the FIFO overwrote words; what is left is 2 samples ending at clock index 20 */
    slot(3, 7);
    slot(0, 7);
    feed(true, 20);
    for (uint32_t k = 0; k < 5; k++) expect(k, k);
    expect(19, 3);
    expect(20, 0);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.overruns);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.partial);
    TEST_ASSERT_EQUAL_UINT32(14, smp.stats.gap_samples); /* index 5 (partial) + 6..18 */
}

/* pbt-findings.md #1: a read returns the OLDEST words of a FIFO that holds more. Slots 0..4 are read, the reader
 * stalls, and the FIFO (here 30 words deep = 10 slots) overflows: at clock index 59 it holds slots 50..59. Reads of
 * 4 slots at a time must give 50..53, then 54..57, not "the newest 4" (56..59, the old placement by n). */
static void test_overrun_with_words_left_in_the_fifo_places_by_level(void)
{
    for (uint32_t k = 0; k < 5; k++) slot(k, 7);
    feed(false, 4);
    for (uint32_t k = 50; k < 54; k++) slot(k, 7);
    feed_level(30, true, 59);
    for (uint32_t k = 54; k < 58; k++) slot(k, 7);
    feed_level(18, false, 0); /* no overrun: placed by the slot counter alone */
    slot(58, 7);
    slot(59, 7);
    feed(false, 0);
    for (uint32_t k = 0; k < 5; k++) expect(k, k);
    for (uint32_t k = 50; k < 60; k++) expect(k, k);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.overruns);
    TEST_ASSERT_EQUAL_UINT32(45, smp.stats.gap_samples); /* 5..49, exactly the slots that were lost */
}

/* The FIFO's oldest slot is usually cut in half by the overrun: 511 words = 1 word of slot 30, then 170 slots. */
static void test_overrun_with_a_half_slot_at_the_fifo_head(void)
{
    for (uint32_t k = 0; k < 5; k++) slot(k, 7);
    feed(false, 4);
    slot(30, 4); /* only the high-g word of slot 30 survived */
    for (uint32_t k = 31; k < 35; k++) slot(k, 7);
    feed_level(511, true, 200);
    for (uint32_t k = 0; k < 5; k++) expect(k, k);
    for (uint32_t k = 31; k < 35; k++) expect(k, k);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.partial);
    TEST_ASSERT_EQUAL_UINT32(26, smp.stats.gap_samples); /* 5..30 */
}

/* The clock is an estimate. When it is one slot early or late, the slot counter of the first word puts it right. */
static void test_overrun_clock_one_slot_off_is_corrected_by_the_slot_counter(void)
{
    for (int late = -1; late <= 1; late++) {
        setUp();
        for (uint32_t k = 0; k < 5; k++) slot(k, 7);
        feed(false, 4);
        for (uint32_t k = 50; k < 54; k++) slot(k, 7);
        feed_level(12, true, (uint32_t)(53 + late));
        for (uint32_t k = 0; k < 5; k++) expect(k, k);
        for (uint32_t k = 50; k < 54; k++) expect(k, k);
        TEST_ASSERT_EQUAL_UINT32(45, smp.stats.gap_samples);
        TEST_ASSERT_EQUAL_UINT32(54, sampling_next_index(&smp));
    }
}

/* FW-5 / FW-8: the IMU lost its settings and was re-initialised. Its FIFO starts empty and its slot counter starts
 * at 0 again, so only the clock knows how long the hole was. It must be a counted gap, not an overrun. */
static void test_imu_restart_is_a_gap_placed_by_the_clock(void)
{
    for (uint32_t k = 0; k < 6; k++) slot(k, 7);
    feed(false, 5);
    slot(6, 3); /* a slot the IMU never finished */
    feed(false, 6);
    sampling_restart(&smp);
    feed(false, 400); /* empty reads while the IMU starts up place nothing */
    feed(false, 800);
    TEST_ASSERT_EQUAL_UINT32(7, sampling_next_index(&smp));
    /* the first words after the restart: slots 1000..1002, their counters starting over at 0 */
    add(LSM_TAG_GYRO, 0, 3, 4, -5), add(LSM_TAG_ACCEL, 0, 0, 1, -2), add(LSM_TAG_HIGHG, 0, 6, 7, -8);
    add(LSM_TAG_GYRO, 1, 13, 14, -15), add(LSM_TAG_ACCEL, 1, 10, 11, -12), add(LSM_TAG_HIGHG, 1, 16, 17, -18);
    add(LSM_TAG_GYRO, 2, 23, 24, -25), add(LSM_TAG_ACCEL, 2, 20, 21, -22), add(LSM_TAG_HIGHG, 2, 26, 27, -28);
    feed(false, 1002);
    for (uint32_t k = 0; k < 6; k++) expect(k, k);
    expect(1000, 0);
    expect(1001, 1);
    expect(1002, 2);
    TEST_ASSERT_EQUAL_UINT32(0, smp.stats.overruns);
    TEST_ASSERT_EQUAL_UINT32(1, smp.stats.partial);
    TEST_ASSERT_EQUAL_UINT32(994, smp.stats.gap_samples); /* 6 (partial) .. 999 */
    /* and the stream carries on by the slot counter */
    slot(3, 7);
    feed(false, 0);
    expect(1003, 3);
}

static void test_imu_restart_with_words_left_in_the_fifo(void)
{
    for (uint32_t k = 0; k < 4; k++) slot(k, 7);
    feed(false, 3);
    sampling_restart(&smp);
    for (uint32_t k = 0; k < 4; k++) slot(k, 7); /* the oldest 4 of 10 slots, the newest at clock 509 */
    feed_level(30, false, 509);
    for (uint32_t k = 0; k < 4; k++) expect(k, k);
    for (uint32_t k = 0; k < 4; k++) expect(500 + k, k);
    TEST_ASSERT_EQUAL_UINT32(496, smp.stats.gap_samples);
}

/* ---- the sample clock ------------------------------------------------------------------------------------------ */
static void test_clock_is_invalid_before_the_first_sample(void)
{
    sampling_clock_t c = { 0 };
    uint32_t v = 77;
    sampling_clock_anchor(&c, 5000, 0, 3, 0); /* words read but no whole sample yet */
    TEST_ASSERT_FALSE(c.valid);
    TEST_ASSERT_EQUAL_UINT32(0, sampling_clock_now(&c, 123456));
    TEST_ASSERT_FALSE(sampling_clock_index_at(&c, 123456, &v));
    TEST_ASSERT_FALSE(sampling_clock_uptime_ms_of(&c, 0, &v));
    TEST_ASSERT_EQUAL_UINT32(77, v);
}

static void test_clock_converts_both_ways_around_the_anchor(void)
{
    sampling_clock_t c = { 0 };
    sampling_clock_anchor(&c, 2000000, 1001, 12, 0); /* sample 1000 is the newest at t = 2.000 s */
    TEST_ASSERT_EQUAL_UINT32(1000, sampling_clock_now(&c, 2000000));
    TEST_ASSERT_EQUAL_UINT32(1004, sampling_clock_now(&c, 2004999));
    TEST_ASSERT_EQUAL_UINT32(1000, sampling_clock_now(&c, 1990000)); /* never before the anchor */
    uint32_t v;
    TEST_ASSERT_TRUE(sampling_clock_index_at(&c, 1997000, &v)); /* a mic event 3 ms before the anchor */
    TEST_ASSERT_EQUAL_UINT32(997, v);
    TEST_ASSERT_TRUE(sampling_clock_index_at(&c, 2010000, &v));
    TEST_ASSERT_EQUAL_UINT32(1010, v);
    TEST_ASSERT_TRUE(sampling_clock_index_at(&c, 1000000, &v)); /* exactly sample 0 */
    TEST_ASSERT_EQUAL_UINT32(0, v);
    TEST_ASSERT_FALSE(sampling_clock_index_at(&c, 999000, &v)); /* before sample 0 */
    TEST_ASSERT_TRUE(sampling_clock_uptime_ms_of(&c, 1000, &v));
    TEST_ASSERT_EQUAL_UINT32(2000, v);
    TEST_ASSERT_TRUE(sampling_clock_uptime_ms_of(&c, 776, &v)); /* an impact 224 samples ago */
    TEST_ASSERT_EQUAL_UINT32(1776, v);
    TEST_ASSERT_TRUE(sampling_clock_uptime_ms_of(&c, 1005, &v));
    TEST_ASSERT_EQUAL_UINT32(2005, v);
}

/* While the reader catches up after a stall, a read returns 32 slots and leaves the newer ones in the FIFO. The
 * clock must point at the newest sample the IMU has produced, not the newest one read, or a mic event would be
 * matched to an IMU sample that many ms too old. */
static void test_clock_counts_the_words_left_in_the_fifo(void)
{
    sampling_clock_t c = { 0 };
    sampling_clock_anchor(&c, 3000000, 133, 96, 415); /* read up to sample 132; 138 more slots wait in the FIFO */
    TEST_ASSERT_EQUAL_UINT32(270, sampling_clock_now(&c, 3000000));
    uint32_t v;
    TEST_ASSERT_TRUE(sampling_clock_index_at(&c, 2999000, &v));
    TEST_ASSERT_EQUAL_UINT32(269, v);
}

static void test_clock_keeps_running_through_empty_reads(void)
{
    sampling_clock_t c = { 0 };
    sampling_clock_anchor(&c, 1000000, 501, 12, 0);
    sampling_clock_anchor(&c, 1004000, 501, 0, 0); /* the IMU has stopped: empty reads must not hold the clock back */
    sampling_clock_anchor(&c, 1500000, 501, 0, 0);
    TEST_ASSERT_EQUAL_UINT32(1000, sampling_clock_now(&c, 1500000));
}

/* Wrap: indices are uint32 and the racket is not expected to run 49 days, but the arithmetic must not break. */
static void test_clock_survives_index_wrap(void)
{
    sampling_clock_t c = { 0 };
    sampling_clock_anchor(&c, 9000000, 3, 12, 0); /* newest index 2, just after the wrap */
    uint32_t v;
    TEST_ASSERT_TRUE(sampling_clock_uptime_ms_of(&c, 0xFFFFFFFEu, &v)); /* 4 samples before the anchor */
    TEST_ASSERT_EQUAL_UINT32(8996, v);
}

static void test_overrun_never_moves_indices_backwards(void)
{
    for (uint32_t k = 0; k < 8; k++) slot(k, 7);
    feed(false, 0);
    slot(0, 7);
    feed(true, 3); /* a clock behind the counter: indices keep going up */
    for (uint32_t k = 0; k < 8; k++) expect(k, k);
    expect(8, 0);
}

static void test_full_ring_counts_and_leaves_an_index_gap(void)
{
    ringbuf_t small;
    ring_sample_t st[4];
    ringbuf_init(&small, st, sizeof st[0], 4);
    sampling_init(&smp, &small, &SC);
    for (uint32_t k = 0; k < 6; k++) slot(k, 7);
    feed(false, 0);
    TEST_ASSERT_EQUAL_UINT32(2, smp.stats.ring_full);
    TEST_ASSERT_EQUAL_UINT32(6, sampling_next_index(&smp));
    ring_sample_t r;
    for (uint32_t k = 0; k < 4; k++) {
        TEST_ASSERT_TRUE(ringbuf_pop(&small, &r));
        TEST_ASSERT_EQUAL_UINT32(k, r.index);
    }
    slot(6, 7);
    feed(false, 0);
    TEST_ASSERT_TRUE(ringbuf_pop(&small, &r));
    TEST_ASSERT_EQUAL_UINT32(6, r.index); /* 4 and 5 are a gap the pipeline sees */
}

static void test_the_extension_store_gets_the_exact_counts_and_a_gap_leaves_a_hole(void)
{
    static ext_slot_t slots[64];
    static ext_store_t xs;
    TEST_ASSERT_TRUE(ext_store_init(&xs, slots, 64));
    sampling_set_extension(&smp, &xs);
    for (uint32_t k = 0; k < 3; k++) slot(k, 7);
    slot(4, 3); /* slot 3 never arrived and slot 4 is missing its high-g word: both are lost */
    for (uint32_t k = 5; k < 8; k++) slot(k, 7);
    feed(false, 0);
    int16_t v[9];
    for (uint32_t idx = 0; idx < 8; idx++) {
        const bool present = ext_store_get(&xs, idx, v);
        if (idx == 3 || idx == 4) {
            TEST_ASSERT_FALSE(present); /* a sample that never completed is not in the store */
        } else {
            TEST_ASSERT_TRUE(present);
            const int16_t b = (int16_t)(idx * 10);
            TEST_ASSERT_EQUAL_INT16(b, v[0]);        /* ax in counts, not in m/s2 */
            TEST_ASSERT_EQUAL_INT16(-(b + 5), v[5]); /* gz */
            TEST_ASSERT_EQUAL_INT16(b + 6, v[6]);    /* hx */
        }
    }
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_clean_stream_gives_consecutive_indices);
    RUN_TEST(test_the_extension_store_gets_the_exact_counts_and_a_gap_leaves_a_hole);
    RUN_TEST(test_sensor_order_inside_a_slot_does_not_matter);
    RUN_TEST(test_slot_split_across_two_reads);
    RUN_TEST(test_partial_slot_is_a_counted_gap);
    RUN_TEST(test_lost_slots_from_the_counter_jump);
    RUN_TEST(test_repeated_counter_means_four_slots_on);
    RUN_TEST(test_other_words_are_ignored_and_counted);
    RUN_TEST(test_overrun_places_the_batch_by_the_clock);
    RUN_TEST(test_overrun_with_words_left_in_the_fifo_places_by_level);
    RUN_TEST(test_overrun_with_a_half_slot_at_the_fifo_head);
    RUN_TEST(test_overrun_clock_one_slot_off_is_corrected_by_the_slot_counter);
    RUN_TEST(test_imu_restart_is_a_gap_placed_by_the_clock);
    RUN_TEST(test_imu_restart_with_words_left_in_the_fifo);
    RUN_TEST(test_clock_is_invalid_before_the_first_sample);
    RUN_TEST(test_clock_converts_both_ways_around_the_anchor);
    RUN_TEST(test_clock_counts_the_words_left_in_the_fifo);
    RUN_TEST(test_clock_keeps_running_through_empty_reads);
    RUN_TEST(test_clock_survives_index_wrap);
    RUN_TEST(test_overrun_never_moves_indices_backwards);
    RUN_TEST(test_full_ring_counts_and_leaves_an_index_gap);
    return UNITY_END();
}
