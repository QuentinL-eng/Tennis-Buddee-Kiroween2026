/* Capture task 2b, first test (CAP-41): the raw extension must never change how shots are delivered.
 * Two runs of the same racket and the same app against the same random link capacity per step: A with no extension, B in
 * raw_debug with the extension running and the store full of data. The shot packets (ShotSummary, WindowChunk) must be
 * the same bytes, in the same order, sent in the same step. Raw blocks may only use what is left. */
#include "unity.h"

#include <stdio.h>
#include <string.h>

#include "backlog.h"
#include "link_ext.h"
#include "storage_fake.h"

#define SHOTS 4
#define FLASH_BYTES (128u * 1024u)
#define STEPS 3000
#define MAXREC 1200

typedef struct {
    int step;
    size_t len;
    uint8_t b[TB_PROTO_MTU_PAYLOAD];
} rec_t;

typedef struct {
    rec_t shot[MAXREC];
    int nshot, nraw, raw_bad, delivered;
    uint32_t first_ack_step;
} run_t;

static run_t run_a, run_b;
static run_t *cur;
static int cap_left, step_no;
static bool model; /* true: one shared pool of POOL buffers that the radio drains; false: fixed capacity per step */
static int used;
#define POOL 12 /* CONFIG_BT_NIMBLE_MSYS_1_BLOCK_COUNT */
static uint8_t mem[FLASH_BYTES];
static fake_flash_t flash;
static backlog_t backlog;
static link_sm_t link;
#define TEST_STORE 2048u /* deeper than the racket can afford: the test is about the order of traffic */
static ext_slot_t slots[TEST_STORE];
static ext_store_t store;
static link_ext_t ext;
static uint32_t ids[SHOTS];

static int16_t val(uint32_t index, int c) { return (int16_t)(index * 3u + (uint32_t)c); }

static int tx(void *ctx, const uint8_t *msg, size_t len)
{
    (void)ctx;
    const bool is_raw = tb_peek_id(msg, len) == TB_MSG_RAW_BLOCK;
    if (model) { /* the extension may only use buffers above the reserve, exactly like tx_raw in link_task.c */
        if (POOL - used <= (is_raw ? RK_EXT_RESERVED_BUFFERS : 0)) return 1;
        used++;
    } else {
        if (cap_left <= 0) return 1; /* the BLE queue is full this step */
        cap_left--;
    }
    TEST_ASSERT_TRUE(len <= TB_PROTO_MTU_PAYLOAD);
    if (is_raw) {
        tb_raw_block_t m;
        TEST_ASSERT_EQUAL_INT(TB_OK, tb_raw_block_decode(&m, msg, len));
        for (uint32_t k = 0; k < m.samples_count; k++) {
            const tb_sample9_t *v = &m.samples[k];
            const int16_t row[9] = { v->ax, v->ay, v->az, v->gx, v->gy, v->gz, v->hx, v->hy, v->hz };
            for (int c = 0; c < 9; c++) {
                if (row[c] != val(m.first_sample + k, c)) cur->raw_bad++; /* wrong data in a block */
            }
        }
        cur->nraw++;
        return 0;
    }
    TEST_ASSERT_TRUE(cur->nshot < MAXREC);
    cur->shot[cur->nshot].step = step_no;
    cur->shot[cur->nshot].len = len;
    memcpy(cur->shot[cur->nshot].b, msg, len);
    cur->nshot++;
    return 0;
}

static void make_shots(void)
{
    for (int s = 0; s < SHOTS; s++) {
        ids[s] = link_shot_id(1, (uint16_t)s);
        static int16_t counts[RK_WINDOW_SAMPLES][9];
        for (uint32_t k = 0; k < RK_WINDOW_SAMPLES; k++) {
            for (int c = 0; c < 9; c++) counts[k][c] = (int16_t)((int)(k * 9 + (uint32_t)c) * (s + 3) - 20000);
        }
        tb_shot_summary_t sum;
        memset(&sum, 0, sizeof sum);
        sum.shot_id = ids[s];
        sum.window_samples = RK_WINDOW_SAMPLES;
        sum.impact_index = RK_WINDOW_PRE_SAMPLES;
        sum.window_chunks = LINK_CHUNKS;
        sum.analysis.tag = TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE;
        const rk_scales_t sc = { 0.0047858f, 0.0012217f, 0.1021555f };
        static uint8_t payload[BACKLOG_MAX_PAYLOAD];
        const int n = link_pack_shot(&sum, counts, &sc, payload, sizeof payload);
        TEST_ASSERT_TRUE(n > 0);
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_put(&backlog, ids[s], payload, (uint32_t)n));
        for (int i = 0; i < 400; i++) backlog_service(&backlog, false, true);
    }
}

/* the app: counts the pieces of each shot and acks the shot when it is whole */
static uint64_t mask[SHOTS];
static bool have_sum[SHOTS];
static int app_seen;

static void app_step(run_t *r)
{
    for (; app_seen < r->nshot; app_seen++) {
        const rec_t *p = &r->shot[app_seen];
        const int id = tb_peek_id(p->b, p->len);
        uint32_t sid = 0;
        if (id == TB_MSG_SHOT_SUMMARY) {
            tb_shot_summary_t s;
            TEST_ASSERT_EQUAL_INT(TB_OK, tb_shot_summary_decode(&s, p->b, p->len));
            sid = s.shot_id;
        } else {
            tb_window_chunk_t c;
            TEST_ASSERT_EQUAL_INT(TB_MSG_WINDOW_CHUNK, id);
            TEST_ASSERT_EQUAL_INT(TB_OK, tb_window_chunk_decode(&c, p->b, p->len));
            sid = c.shot_id;
        }
        for (int s = 0; s < SHOTS; s++) {
            if (ids[s] != sid) continue;
            if (id == TB_MSG_SHOT_SUMMARY) have_sum[s] = true;
            else {
                tb_window_chunk_t c;
                (void)tb_window_chunk_decode(&c, p->b, p->len);
                mask[s] |= (uint64_t)1 << c.index;
            }
            const uint64_t all = ((uint64_t)1 << LINK_CHUNKS) - 1u;
            if (have_sum[s] && mask[s] == all) {
                have_sum[s] = false;
                mask[s] = 0;
                r->delivered++;
                TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, link_sm_on_ack(&link, sid));
            }
        }
    }
}

static void run(run_t *r, bool raw, uint32_t seed)
{
    cur = r;
    used = 0;
    memset(r, 0, sizeof *r);
    memset(mask, 0, sizeof mask);
    memset(have_sum, 0, sizeof have_sum);
    app_seen = 0;
    TEST_ASSERT_TRUE(fake_flash_init(&flash, mem, FLASH_BYTES, RK_FLASH_SECTOR_BYTES, RK_FLASH_PAGE_BYTES));
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&backlog, &flash.storage));
    const link_tx_t t = { tx, NULL };
    link_sm_init(&link, &backlog, &t);
    link_sm_connected(&link, true, 0);
    make_shots();

    TEST_ASSERT_TRUE(ext_store_init(&store, slots, TEST_STORE));
    int16_t v[9];
    for (uint32_t i = 0; i < 1900; i++) {
        for (int c = 0; c < 9; c++) v[c] = val(i, c);
        ext_store_push(&store, i, v);
    }
    const rk_scales_t sc = { 0.0047858f, 0.0012217f, 0.1021555f };
    link_ext_init(&ext, &sc);
    if (raw) link_ext_on_window(&ext, &store, 1500);

    uint32_t rng = seed, next_sample = 1900, now = 0;
    for (step_no = 0; step_no < STEPS; step_no++) {
        rng = rng * 1664525u + 1013904223u;
        cap_left = (int)((rng >> 16) % 5u); /* 0..4 notifications fit this step */
        if (model) { /* the radio takes 0..3 buffers off the pool per step (a connection event) */
            used -= (int)((rng >> 20) % 4u);
            if (used < 0) used = 0;
        }
        for (int k = 0; k < 10; k++, next_sample++) { /* 10 ms of new samples, like the sampling task */
            for (int c = 0; c < 9; c++) v[c] = val(next_sample, c);
            ext_store_push(&store, next_sample, v);
        }
        link_sm_poll(&link, now);
        (void)link_ext_pump(&ext, &store, &link, &t, raw, 2);
        app_step(r);
        backlog_service(&backlog, true, true);
        now += 10;
    }
}

static void expect_same_shot_traffic(void)
{
    TEST_ASSERT_EQUAL_INT(SHOTS, run_a.delivered);
    TEST_ASSERT_EQUAL_INT(SHOTS, run_b.delivered);
    TEST_ASSERT_EQUAL_INT(run_a.nshot, run_b.nshot);
    for (int i = 0; i < run_a.nshot; i++) {
        TEST_ASSERT_EQUAL_INT(run_a.shot[i].step, run_b.shot[i].step); /* same step: never delayed */
        TEST_ASSERT_EQUAL_UINT32(run_a.shot[i].len, run_b.shot[i].len);
        TEST_ASSERT_EQUAL_MEMORY(run_a.shot[i].b, run_b.shot[i].b, run_a.shot[i].len); /* same bytes */
    }
}

void setUp(void) { model = false; }
void tearDown(void) {}

static void test_shots_are_delivered_exactly_as_without_the_extension_over_many_link_patterns(void)
{
    for (uint32_t seed = 1; seed <= 12; seed++) {
        run(&run_a, false, seed);
        run(&run_b, true, seed);
        expect_same_shot_traffic();
        TEST_ASSERT_EQUAL_INT(0, run_a.nraw);   /* production mode sends no raw block at all */
        TEST_ASSERT_TRUE(run_b.nraw > 50);      /* and the extension really ran: the test is not vacuous */
        TEST_ASSERT_EQUAL_INT(0, run_b.raw_bad); /* every block holds the samples the store was given */
    }
}

/* With one shared buffer pool the extension can occupy buffers a shot packet needs next. The reserve bounds that
 * delay. Same bytes in the same order always; the delay of any shot packet is at most MAX_DELAY_STEPS steps. */
#define MAX_DELAY_STEPS 3
static void test_with_a_shared_buffer_pool_the_reserve_keeps_shot_delay_small(void)
{
    int worst = 0;
    for (uint32_t seed = 1; seed <= 12; seed++) {
        model = true;
        run(&run_a, false, seed);
        run(&run_b, true, seed);
        TEST_ASSERT_EQUAL_INT(SHOTS, run_a.delivered);
        TEST_ASSERT_EQUAL_INT(SHOTS, run_b.delivered);
        TEST_ASSERT_EQUAL_INT(run_a.nshot, run_b.nshot);
        TEST_ASSERT_TRUE(run_b.nraw > 50);
        for (int i = 0; i < run_a.nshot; i++) {
            TEST_ASSERT_EQUAL_UINT32(run_a.shot[i].len, run_b.shot[i].len);
            TEST_ASSERT_EQUAL_MEMORY(run_a.shot[i].b, run_b.shot[i].b, run_a.shot[i].len);
            const int d = run_b.shot[i].step - run_a.shot[i].step;
            if (d > worst) worst = d;
        }
    }
    printf("worst shot packet delay with the extension running: %d steps of 10 ms\n", worst);
    TEST_ASSERT_TRUE(worst <= MAX_DELAY_STEPS);
}

static void test_a_completely_full_link_sends_no_raw_block(void)
{
    run(&run_b, true, 99);
    cur = &run_b;
    uint32_t newest;
    TEST_ASSERT_TRUE(ext_store_newest(&store, &newest));
    /* a link that never has room: nothing is sent, nothing is lost, nothing is counted as sent */
    link_ext_init(&ext, &(rk_scales_t){ 1.0f, 1.0f, 1.0f });
    link_ext_on_window(&ext, &store, newest - 200u); /* a shot a moment ago */
    link_sm_t idle;
    memset(&idle, 0, sizeof idle);
    idle.connected = true;
    idle.in_flight = false;
    const link_tx_t t = { tx, NULL };
    cap_left = 0;
    TEST_ASSERT_EQUAL_UINT32(0, link_ext_pump(&ext, &store, &idle, &t, true, 8));
    TEST_ASSERT_EQUAL_UINT32(0, ext.sched.blocks_sent);
    cap_left = 3; /* room again: the same block goes out, nothing was skipped */
    TEST_ASSERT_EQUAL_UINT32(3, link_ext_pump(&ext, &store, &idle, &t, true, 8));
    TEST_ASSERT_EQUAL_UINT32(3, ext.sched.blocks_sent);
}

static void test_a_shot_still_waiting_to_be_sent_keeps_the_extension_quiet(void)
{
    link_sm_t busy;
    memset(&busy, 0, sizeof busy);
    busy.connected = true;
    busy.in_flight = true;
    busy.next = 3; /* chunks still to go */
    TEST_ASSERT_FALSE(link_sm_drained(&busy));
    busy.next = LINK_CHUNKS + 1u;
    TEST_ASSERT_TRUE(link_sm_drained(&busy));  /* only the ack is missing */
    busy.resend = 1;
    TEST_ASSERT_FALSE(link_sm_drained(&busy)); /* the app asked for a chunk again */
    busy.resend = 0;
    busy.tx_blocked = true;
    TEST_ASSERT_FALSE(link_sm_drained(&busy)); /* the queue was full on the last try */
    busy.tx_blocked = false;
    busy.connected = false;
    TEST_ASSERT_FALSE(link_sm_drained(&busy));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_shots_are_delivered_exactly_as_without_the_extension_over_many_link_patterns);
    RUN_TEST(test_with_a_shared_buffer_pool_the_reserve_keeps_shot_delay_small);
    RUN_TEST(test_a_completely_full_link_sends_no_raw_block);
    RUN_TEST(test_a_shot_still_waiting_to_be_sent_keeps_the_extension_quiet);
    return UNITY_END();
}
