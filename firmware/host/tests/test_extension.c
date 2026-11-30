/* Capture task 2b (CAP-37, CAP-38): the middle-out store and scheduler. Every sample holds a value computed from its
 * index, so a block can be checked against what the store was given. */
#include "unity.h"

#include <string.h>

#include "extension.h"

#define BIG 2048u /* the tests need history deeper than the racket can afford (RK_EXT_STORE_SAMPLES) */
#define PRE ((uint32_t)RK_WINDOW_PRE_SAMPLES)
#define POST ((uint32_t)RK_WINDOW_POST_SAMPLES)

static ext_slot_t big_slots[BIG];
static ext_slot_t small_slots[64];
static ext_store_t big, small;
static ext_sched_t sched;

static int16_t val(uint32_t index, int c) { return (int16_t)(index * 3u + (uint32_t)c); }

static void put(ext_store_t *s, uint32_t index)
{
    int16_t v[9];
    for (int c = 0; c < 9; c++) v[c] = val(index, c);
    ext_store_push(s, index, v);
}

static void fill(ext_store_t *s, uint32_t from, uint32_t to) /* inclusive */
{
    for (uint32_t i = from; i <= to; i++) put(s, i);
}

static void check_block(const ext_block_t *b)
{
    TEST_ASSERT_TRUE(b->n >= 1 && b->n <= EXT_BLOCK_SAMPLES);
    for (uint8_t k = 0; k < b->n; k++) {
        for (int c = 0; c < 9; c++) TEST_ASSERT_EQUAL_INT16(val(b->first_sample + k, c), b->counts[k][c]);
    }
}

void setUp(void)
{
    TEST_ASSERT_TRUE(ext_store_init(&big, big_slots, BIG));
    TEST_ASSERT_TRUE(ext_store_init(&small, small_slots, 64));
    ext_sched_init(&sched);
}
void tearDown(void) {}

static void test_store_refuses_a_bad_capacity(void)
{
    ext_slot_t s[48];
    ext_store_t st;
    TEST_ASSERT_FALSE(ext_store_init(&st, s, 48)); /* not a power of two */
    TEST_ASSERT_FALSE(ext_store_init(&st, s, 8));  /* too small to be useful */
    TEST_ASSERT_FALSE(ext_store_init(&st, NULL, 64));
}

static void test_store_returns_what_was_written_and_nothing_else(void)
{
    uint32_t newest;
    int16_t v[9];
    TEST_ASSERT_FALSE(ext_store_newest(&small, &newest));
    TEST_ASSERT_FALSE(ext_store_get(&small, 0, v));
    fill(&small, 10, 20);
    TEST_ASSERT_TRUE(ext_store_newest(&small, &newest));
    TEST_ASSERT_EQUAL_UINT32(20, newest);
    TEST_ASSERT_TRUE(ext_store_get(&small, 15, v));
    for (int c = 0; c < 9; c++) TEST_ASSERT_EQUAL_INT16(val(15, c), v[c]);
    TEST_ASSERT_FALSE(ext_store_get(&small, 9, v));  /* never written */
    TEST_ASSERT_FALSE(ext_store_get(&small, 21, v)); /* not yet */
    fill(&small, 21, 80);                            /* 64 slots: 10..16 are gone, 17.. are held */
    TEST_ASSERT_FALSE(ext_store_get(&small, 15, v));
    TEST_ASSERT_TRUE(ext_store_get(&small, 80, v));
    TEST_ASSERT_TRUE(ext_store_get(&small, 17, v));
}

static void test_first_blocks_are_nearest_the_window_and_sides_alternate(void)
{
    const uint32_t impact = 1500;
    fill(&big, 0, 1999);
    ext_sched_start(&sched, &big, impact);
    ext_block_t b;
    uint32_t back_edge = impact - PRE; /* samples below this are wanted; the window holds this one */
    uint32_t fwd_edge = impact + POST;
    for (int turn = 0; turn < 10; turn++) {
        TEST_ASSERT_TRUE(ext_sched_peek(&sched, &big, &b));
        check_block(&b);
        TEST_ASSERT_EQUAL_UINT8(EXT_BLOCK_SAMPLES, b.n);
        if (turn % 2 == 0) { /* before the window: ends right below it */
            TEST_ASSERT_EQUAL_UINT32(back_edge - EXT_BLOCK_SAMPLES, b.first_sample);
            back_edge -= EXT_BLOCK_SAMPLES;
        } else {             /* after the window: starts right above it */
            TEST_ASSERT_EQUAL_UINT32(fwd_edge, b.first_sample);
            fwd_edge += EXT_BLOCK_SAMPLES;
        }
        ext_sched_commit(&sched);
    }
    TEST_ASSERT_EQUAL_UINT32(10, sched.blocks_sent);
    TEST_ASSERT_EQUAL_UINT32(80, sched.samples_sent);
}

static void test_peek_does_not_move_until_commit(void)
{
    fill(&big, 0, 1999);
    ext_sched_start(&sched, &big, 1500);
    ext_block_t a, b;
    TEST_ASSERT_TRUE(ext_sched_peek(&sched, &big, &a));
    TEST_ASSERT_TRUE(ext_sched_peek(&sched, &big, &b)); /* the link refused the first: ask again */
    TEST_ASSERT_EQUAL_UINT32(a.first_sample, b.first_sample);
    TEST_ASSERT_EQUAL_MEMORY(a.counts, b.counts, sizeof a.counts);
    ext_sched_commit(&sched);
    TEST_ASSERT_TRUE(ext_sched_peek(&sched, &big, &b));
    TEST_ASSERT_TRUE(b.first_sample != a.first_sample);
}

static void test_the_after_side_waits_for_a_whole_block_and_the_other_side_goes_on(void)
{
    const uint32_t impact = 100; /* nothing wanted before: PRE samples of history do not exist */
    fill(&big, 0, impact + POST + 2); /* only 3 samples after the window so far */
    ext_sched_start(&sched, &big, impact);
    TEST_ASSERT_TRUE(sched.back_done);
    ext_block_t b;
    TEST_ASSERT_FALSE(ext_sched_peek(&sched, &big, &b));
    fill(&big, impact + POST + 3, impact + POST + 7);
    TEST_ASSERT_TRUE(ext_sched_peek(&sched, &big, &b));
    TEST_ASSERT_EQUAL_UINT32(impact + POST, b.first_sample);
    check_block(&b);
}

static void test_a_side_with_nothing_gives_its_turn_to_the_other(void)
{
    fill(&big, 0, 1999);
    ext_sched_start(&sched, &big, 1500);
    ext_block_t b;
    sched.fwd_done = true; /* only the before side has anything */
    for (int i = 0; i < 4; i++) {
        TEST_ASSERT_TRUE(ext_sched_peek(&sched, &big, &b));
        ext_sched_commit(&sched);
    }
    TEST_ASSERT_EQUAL_UINT32(1500 - PRE - 4u * EXT_BLOCK_SAMPLES, b.first_sample);
}

static void test_a_new_shot_ends_the_old_one_and_counts_what_was_not_sent(void)
{
    fill(&big, 0, 1999);
    ext_sched_start(&sched, &big, 1500);
    ext_block_t b;
    TEST_ASSERT_TRUE(ext_sched_peek(&sched, &big, &b)); /* one block before the window */
    ext_sched_commit(&sched);
    ext_sched_stop(&sched, &big);
    /* before: samples 0..1115 wanted, 8 sent -> 1108 left. after: 1564..1999 exist, none sent -> 436 */
    TEST_ASSERT_EQUAL_UINT32(1108u + 436u, sched.abandoned);
    TEST_ASSERT_FALSE(sched.active);
    TEST_ASSERT_FALSE(ext_sched_peek(&sched, &big, &b));
}

static void test_a_slow_link_loses_samples_to_the_store_and_says_so(void)
{
    const uint32_t impact = 100;
    fill(&small, 0, impact + POST + 20);
    ext_sched_start(&sched, &small, impact);
    ext_block_t b;
    TEST_ASSERT_TRUE(ext_sched_peek(&sched, &small, &b)); /* the link is busy and never commits... */
    fill(&small, impact + POST + 21, impact + POST + 400); /* ...and 380 samples go by */
    TEST_ASSERT_TRUE(ext_sched_peek(&sched, &small, &b));
    check_block(&b);
    uint32_t newest;
    TEST_ASSERT_TRUE(ext_store_newest(&small, &newest));
    TEST_ASSERT_TRUE(b.first_sample > impact + POST);       /* it skipped ahead to what the store still holds */
    TEST_ASSERT_TRUE(sched.abandoned >= b.first_sample - (impact + POST));
    TEST_ASSERT_TRUE(newest - b.first_sample < 64u);
}

static void test_a_caught_up_link_sends_every_sample_after_the_shot_once_until_the_time_limit(void)
{
    const uint32_t impact = 100;
    fill(&small, 0, impact + POST - 1);
    ext_sched_start(&sched, &small, impact);
    uint32_t next = impact + POST; /* every sample from here up must arrive once, in order */
    const uint32_t last = impact + (uint32_t)RK_EXT_TIME_LIMIT_SAMPLES;
    ext_block_t b;
    for (uint32_t i = impact + POST; i <= last + 100; i++) {
        put(&small, i);
        while (ext_sched_peek(&sched, &small, &b)) {
            check_block(&b);
            TEST_ASSERT_EQUAL_UINT32(next, b.first_sample);
            next += b.n;
            ext_sched_commit(&sched);
        }
    }
    TEST_ASSERT_EQUAL_UINT32(last + 1u, next);
    TEST_ASSERT_FALSE(sched.active); /* time limit reached, both sides finished */
    TEST_ASSERT_EQUAL_UINT32(0, sched.abandoned);
}

static void test_holes_in_the_store_never_end_up_in_a_block(void)
{
    const uint32_t impact = 1500;
    fill(&big, 0, 1099);
    fill(&big, 1104, 1999); /* 1100..1103 never arrived (a sampling gap) */
    ext_sched_start(&sched, &big, impact);
    ext_block_t b;
    uint32_t seen_below = 0;
    for (int i = 0; i < 400 && ext_sched_peek(&sched, &big, &b); i++) {
        check_block(&b);
        for (uint8_t k = 0; k < b.n; k++) {
            const uint32_t idx = b.first_sample + k;
            TEST_ASSERT_FALSE(idx >= 1100u && idx <= 1103u);
            if (idx < 1100u) seen_below++;
        }
        ext_sched_commit(&sched);
    }
    TEST_ASSERT_TRUE(seen_below > 0); /* the extension went on below the hole */
}

static void test_an_empty_store_gives_nothing_and_does_not_crash(void)
{
    ext_block_t b;
    ext_sched_start(&sched, &big, 5000);
    TEST_ASSERT_FALSE(ext_sched_peek(&sched, &big, &b));
    ext_sched_commit(&sched); /* commit with nothing pending is harmless */
    ext_sched_stop(&sched, &big);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_store_refuses_a_bad_capacity);
    RUN_TEST(test_store_returns_what_was_written_and_nothing_else);
    RUN_TEST(test_first_blocks_are_nearest_the_window_and_sides_alternate);
    RUN_TEST(test_peek_does_not_move_until_commit);
    RUN_TEST(test_the_after_side_waits_for_a_whole_block_and_the_other_side_goes_on);
    RUN_TEST(test_a_side_with_nothing_gives_its_turn_to_the_other);
    RUN_TEST(test_a_new_shot_ends_the_old_one_and_counts_what_was_not_sent);
    RUN_TEST(test_a_slow_link_loses_samples_to_the_store_and_says_so);
    RUN_TEST(test_a_caught_up_link_sends_every_sample_after_the_shot_once_until_the_time_limit);
    RUN_TEST(test_holes_in_the_store_never_end_up_in_a_block);
    RUN_TEST(test_an_empty_store_gives_nothing_and_does_not_crash);
    return UNITY_END();
}
