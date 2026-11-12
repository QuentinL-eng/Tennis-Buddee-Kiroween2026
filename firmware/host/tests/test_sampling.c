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
    sampling_feed(&smp, w, nw, overrun, now);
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

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_clean_stream_gives_consecutive_indices);
    RUN_TEST(test_sensor_order_inside_a_slot_does_not_matter);
    RUN_TEST(test_slot_split_across_two_reads);
    RUN_TEST(test_partial_slot_is_a_counted_gap);
    RUN_TEST(test_lost_slots_from_the_counter_jump);
    RUN_TEST(test_repeated_counter_means_four_slots_on);
    RUN_TEST(test_other_words_are_ignored_and_counted);
    RUN_TEST(test_overrun_places_the_batch_by_the_clock);
    RUN_TEST(test_overrun_never_moves_indices_backwards);
    RUN_TEST(test_full_ring_counts_and_leaves_an_index_gap);
    return UNITY_END();
}
