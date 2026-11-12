/* Firmware task 3: typed event queues (FW-33). Uses a sample event type; real event structs come with modules. */
#include "unity.h"

#include <pthread.h>

#include "events.h"

void setUp(void) {}
void tearDown(void) {}

typedef struct {
    uint32_t shot_id;
    uint16_t chunk;
    float jump_mps2;
} ev_test_t;

static void test_roundtrip_in_order(void)
{
    evq_t q;
    ev_test_t store[4], out;
    TEST_ASSERT_TRUE(evq_init(&q, store, sizeof(ev_test_t), 4));
    for (uint32_t i = 0; i < 3; i++) {
        ev_test_t e = { i, (uint16_t)(i * 2), 9.5f * (float)i };
        TEST_ASSERT_TRUE(evq_send(&q, &e, 0));
    }
    TEST_ASSERT_EQUAL_UINT32(3, evq_count(&q));
    for (uint32_t i = 0; i < 3; i++) {
        TEST_ASSERT_TRUE(evq_receive(&q, &out, 0));
        TEST_ASSERT_EQUAL_UINT32(i, out.shot_id);
        TEST_ASSERT_EQUAL_UINT16(i * 2, out.chunk);
        TEST_ASSERT_EQUAL_FLOAT(9.5f * (float)i, out.jump_mps2);
    }
}

static void test_timeouts_when_empty_or_full(void)
{
    evq_t q;
    ev_test_t store[2], e = { 1, 2, 3 }, out;
    evq_init(&q, store, sizeof e, 2);
    TEST_ASSERT_FALSE(evq_receive(&q, &out, 0));
    TEST_ASSERT_FALSE(evq_receive(&q, &out, 20)); /* waits 20 ms, then gives up */
    TEST_ASSERT_TRUE(evq_send(&q, &e, 0));
    TEST_ASSERT_TRUE(evq_send(&q, &e, 0));
    TEST_ASSERT_FALSE(evq_send(&q, &e, 20));
}

static void test_high_water_mark(void)
{
    evq_t q;
    ev_test_t store[8], e = { 0 }, out;
    evq_init(&q, store, sizeof e, 8);
    for (int i = 0; i < 5; i++) evq_send(&q, &e, 0);
    for (int i = 0; i < 5; i++) evq_receive(&q, &out, 0);
    evq_send(&q, &e, 0);
    TEST_ASSERT_EQUAL_UINT32(1, evq_count(&q));
    TEST_ASSERT_EQUAL_UINT32(5, evq_high_water(&q));
}

static evq_t shared_q;

static void *sender(void *arg)
{
    (void)arg;
    for (uint32_t i = 0; i < 10000; i++) {
        ev_test_t e = { i, 0, 0 };
        evq_send(&shared_q, &e, EVQ_FOREVER);
    }
    return NULL;
}

static void test_blocking_between_threads(void)
{
    ev_test_t store[4], out;
    evq_init(&shared_q, store, sizeof out, 4);
    pthread_t t;
    pthread_create(&t, NULL, sender, NULL);
    for (uint32_t i = 0; i < 10000; i++) {
        TEST_ASSERT_TRUE(evq_receive(&shared_q, &out, 1000));
        TEST_ASSERT_EQUAL_UINT32(i, out.shot_id);
    }
    pthread_join(t, NULL);
    TEST_ASSERT_EQUAL_UINT32(4, evq_high_water(&shared_q));
}

static void test_init_rejects_bad_arguments(void)
{
    evq_t q;
    ev_test_t store[1];
    TEST_ASSERT_FALSE(evq_init(&q, NULL, sizeof(ev_test_t), 1));
    TEST_ASSERT_FALSE(evq_init(&q, store, 0, 1));
    TEST_ASSERT_FALSE(evq_init(&q, store, sizeof(ev_test_t), 0));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_roundtrip_in_order);
    RUN_TEST(test_timeouts_when_empty_or_full);
    RUN_TEST(test_high_water_mark);
    RUN_TEST(test_blocking_between_threads);
    RUN_TEST(test_init_rejects_bad_arguments);
    return UNITY_END();
}
