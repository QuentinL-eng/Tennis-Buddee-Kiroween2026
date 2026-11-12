/* Firmware task 2: SPSC ring, single-threaded behaviour (FW-8). Threaded behaviour: test_ringbuf_threads.c. */
#include "unity.h"

#include "ringbuf.h"

void setUp(void) {}
void tearDown(void) {}

typedef struct {
    uint32_t index;
    float value[9];
} elem_t;

static void test_init_rejects_bad_arguments(void)
{
    ringbuf_t rb;
    elem_t store[8];
    TEST_ASSERT_FALSE(ringbuf_init(&rb, store, sizeof(elem_t), 6)); /* not a power of two */
    TEST_ASSERT_FALSE(ringbuf_init(&rb, store, sizeof(elem_t), 1));
    TEST_ASSERT_FALSE(ringbuf_init(&rb, NULL, sizeof(elem_t), 8));
    TEST_ASSERT_FALSE(ringbuf_init(&rb, store, 0, 8));
    TEST_ASSERT_TRUE(ringbuf_init(&rb, store, sizeof(elem_t), 8));
    TEST_ASSERT_EQUAL_UINT32(8, ringbuf_capacity(&rb));
}

static void test_fifo_order_and_empty(void)
{
    ringbuf_t rb;
    elem_t store[8], e = { 0 }, out;
    ringbuf_init(&rb, store, sizeof e, 8);
    TEST_ASSERT_FALSE(ringbuf_pop(&rb, &out));
    for (uint32_t i = 0; i < 5; i++) {
        e.index = i;
        e.value[8] = (float)i;
        TEST_ASSERT_TRUE(ringbuf_push(&rb, &e));
    }
    TEST_ASSERT_EQUAL_UINT32(5, ringbuf_count(&rb));
    for (uint32_t i = 0; i < 5; i++) {
        TEST_ASSERT_TRUE(ringbuf_pop(&rb, &out));
        TEST_ASSERT_EQUAL_UINT32(i, out.index);
        TEST_ASSERT_EQUAL_FLOAT((float)i, out.value[8]);
    }
    TEST_ASSERT_FALSE(ringbuf_pop(&rb, &out));
}

static void test_full_ring_drops_newest_and_counts(void)
{
    ringbuf_t rb;
    elem_t store[4], e = { 0 }, out;
    ringbuf_init(&rb, store, sizeof e, 4);
    for (uint32_t i = 0; i < 7; i++) {
        e.index = i;
        TEST_ASSERT_EQUAL(i < 4, ringbuf_push(&rb, &e));
    }
    TEST_ASSERT_EQUAL_UINT32(3, ringbuf_dropped(&rb));
    TEST_ASSERT_EQUAL_UINT32(4, ringbuf_count(&rb));
    TEST_ASSERT_TRUE(ringbuf_pop(&rb, &out));
    TEST_ASSERT_EQUAL_UINT32(0, out.index); /* oldest kept; the consumer will see the index jump 3 -> 7 */
}

static void test_wraps_around_many_times(void)
{
    ringbuf_t rb;
    elem_t store[4], e = { 0 }, out;
    ringbuf_init(&rb, store, sizeof e, 4);
    for (uint32_t i = 0; i < 1000; i++) {
        e.index = i;
        TEST_ASSERT_TRUE(ringbuf_push(&rb, &e));
        TEST_ASSERT_TRUE(ringbuf_pop(&rb, &out));
        TEST_ASSERT_EQUAL_UINT32(i, out.index);
    }
    TEST_ASSERT_EQUAL_UINT32(0, ringbuf_dropped(&rb));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_init_rejects_bad_arguments);
    RUN_TEST(test_fifo_order_and_empty);
    RUN_TEST(test_full_ring_drops_newest_and_counts);
    RUN_TEST(test_wraps_around_many_times);
    return UNITY_END();
}
