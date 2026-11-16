/* Firmware task 8: acked delivery against a fake app that decodes the real protocol (FW-15, FW-16).
 * Every scenario must end with every shot delivered exactly once (after the app's de-duplication by shot id) and
 * every window byte-identical to what the racket packed. */
#include "unity.h"

#include <string.h>

#include "backlog.h"
#include "link_sm.h"
#include "storage_fake.h"

#define SHOTS 6
#define FLASH_BYTES (128u * 1024u)
#define MAX_PKTS 512

static uint8_t mem[FLASH_BYTES];
static fake_flash_t flash;
static backlog_t backlog;
static link_sm_t link;
static uint8_t payload[BACKLOG_MAX_PAYLOAD];
static int16_t counts[SHOTS][RK_WINDOW_SAMPLES][9];
static uint32_t ids[SHOTS];

/* ---- racket side -------------------------------------------------------------------------------------------- */
static uint8_t pkt[MAX_PKTS][TB_PROTO_MTU_PAYLOAD];
static size_t pkt_len[MAX_PKTS];
static int npkt, sends, busy_every; /* busy_every > 0: every n-th send reports a full BLE queue */

static int tx(void *ctx, const uint8_t *msg, size_t len)
{
    (void)ctx;
    TEST_ASSERT_TRUE(len <= TB_PROTO_MTU_PAYLOAD); /* every packet fits one notification */
    sends++;
    if (busy_every && sends % busy_every == 0) return 1;
    TEST_ASSERT_TRUE(npkt < MAX_PKTS);
    memcpy(pkt[npkt], msg, len);
    pkt_len[npkt++] = len;
    return 0;
}

static void make_shots(uint16_t boot)
{
    for (int s = 0; s < SHOTS; s++) {
        ids[s] = link_shot_id(boot, (uint16_t)s);
        for (uint32_t k = 0; k < RK_WINDOW_SAMPLES; k++) {
            for (int c = 0; c < 9; c++) counts[s][k][c] = (int16_t)((int)(k * 9 + (uint32_t)c) * (s + 3) - 20000);
        }
        tb_shot_summary_t sum;
        memset(&sum, 0, sizeof sum);
        sum.shot_id = ids[s];
        sum.window_samples = RK_WINDOW_SAMPLES;
        sum.impact_index = RK_WINDOW_PRE_SAMPLES;
        sum.window_chunks = LINK_CHUNKS;
        sum.analysis.tag = TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE; /* shot analysis: firmware task 13 */
        rk_scales_t sc = { 0.0047858f, 0.0012217f, 0.1021555f };
        int n = link_pack_shot(&sum, (const int16_t(*)[9])counts[s], &sc, payload, sizeof payload);
        TEST_ASSERT_TRUE(n > 0 && (uint32_t)n <= BACKLOG_MAX_PAYLOAD);
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_put(&backlog, ids[s], payload, (uint32_t)n));
        for (int i = 0; i < 400; i++) backlog_service(&backlog, false, link.connected); /* spill per policy */
    }
}

/* ---- fake app ----------------------------------------------------------------------------------------------- */
typedef struct {
    bool have_summary;
    uint32_t shot_id;
    uint64_t chunks;
    int16_t window[RK_WINDOW_SAMPLES][9];
} assembly_t;

static assembly_t asm_;
static uint32_t delivered[64];
static int ndelivered, duplicates, acks_sent;
static int drop_pkt_at;   /* index (in this run's packet stream) to drop, -1 none */
static int drop_ack_once; /* drop the first ack */
static int pkts_seen;

static int find_delivered(uint32_t id)
{
    for (int i = 0; i < ndelivered; i++) if (delivered[i] == id) return i;
    return -1;
}

static void check_window(uint32_t id)
{
    for (int s = 0; s < SHOTS; s++) {
        if (ids[s] == id) {
            TEST_ASSERT_EQUAL_MEMORY(counts[s], asm_.window, sizeof asm_.window);
            return;
        }
    }
    TEST_FAIL_MESSAGE("unknown shot id delivered");
}

/* Process queued packets; returns true if the racket went quiet this step (nothing arrived). */
static bool app_step(uint32_t now)
{
    bool quiet = npkt == 0;
    for (int i = 0; i < npkt; i++, pkts_seen++) {
        if (pkts_seen == drop_pkt_at) continue; /* lost over the air */
        int id = tb_peek_id(pkt[i], pkt_len[i]);
        if (id == TB_MSG_SHOT_SUMMARY) {
            tb_shot_summary_t s;
            TEST_ASSERT_EQUAL_INT(TB_OK, tb_shot_summary_decode(&s, pkt[i], pkt_len[i]));
            if (!asm_.have_summary || asm_.shot_id != s.shot_id) {
                memset(&asm_, 0, sizeof asm_);
                asm_.have_summary = true;
                asm_.shot_id = s.shot_id;
            }
        } else {
            tb_window_chunk_t c;
            TEST_ASSERT_EQUAL_INT(TB_MSG_WINDOW_CHUNK, id);
            TEST_ASSERT_EQUAL_INT(TB_OK, tb_window_chunk_decode(&c, pkt[i], pkt_len[i]));
            if (!asm_.have_summary || c.shot_id != asm_.shot_id) continue; /* chunk of a shot we have no summary for */
            for (uint32_t k = 0; k < c.samples_count; k++) {
                const tb_sample9_t *v = &c.samples[k];
                const int16_t row[9] = { v->ax, v->ay, v->az, v->gx, v->gy, v->gz, v->hx, v->hy, v->hz };
                memcpy(asm_.window[c.first_sample + k], row, sizeof row);
            }
            asm_.chunks |= (uint64_t)1 << c.index;
        }
    }
    npkt = 0;
    const uint64_t all = (LINK_CHUNKS == 64) ? ~0ull : (((uint64_t)1 << LINK_CHUNKS) - 1u);
    if (asm_.have_summary && asm_.chunks == all) {
        if (find_delivered(asm_.shot_id) < 0) {
            check_window(asm_.shot_id);
            delivered[ndelivered++] = asm_.shot_id;
        } else {
            duplicates++; /* de-duplicated by shot id: not delivered twice */
        }
        uint32_t id = asm_.shot_id;
        asm_.have_summary = false;
        if (drop_ack_once) {
            drop_ack_once = 0; /* this ack is lost on the way to the racket */
        } else {
            acks_sent++;
            TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, link_sm_on_ack(&link, id));
        }
    } else if (quiet && asm_.have_summary && asm_.chunks != all) {
        uint8_t missing[LINK_CHUNKS];
        size_t n = 0;
        for (uint8_t c = 0; c < LINK_CHUNKS; c++) if (!(asm_.chunks & ((uint64_t)1 << c))) missing[n++] = c;
        TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, link_sm_on_request_chunks(&link, asm_.shot_id, missing, n));
    }
    (void)now;
    return quiet;
}

static uint32_t now_ms;

static void run(int steps)
{
    for (int i = 0; i < steps && ndelivered < SHOTS; i++) {
        link_sm_poll(&link, now_ms);
        app_step(now_ms);
        backlog_service(&backlog, true, link.connected);
        now_ms += 10;
    }
}

static void reboot_racket(void)
{
    fake_flash_power_on(&flash);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&backlog, &flash.storage)); /* RAM records are gone */
    link_tx_t t = { tx, NULL };
    link_sm_init(&link, &backlog, &t);
    link_sm_connected(&link, true, now_ms);
}

void setUp(void)
{
    TEST_ASSERT_TRUE(fake_flash_init(&flash, mem, FLASH_BYTES, RK_FLASH_SECTOR_BYTES, RK_FLASH_PAGE_BYTES));
    backlog_init(&backlog, &flash.storage);
    link_tx_t t = { tx, NULL };
    link_sm_init(&link, &backlog, &t);
    memset(&asm_, 0, sizeof asm_);
    ndelivered = duplicates = acks_sent = npkt = sends = busy_every = pkts_seen = 0;
    drop_pkt_at = -1;
    drop_ack_once = 0;
    now_ms = 1000;
}
void tearDown(void) {}

static void expect_all_once(void)
{
    TEST_ASSERT_EQUAL_INT(SHOTS, ndelivered);
    for (int s = 0; s < SHOTS; s++) TEST_ASSERT_TRUE(find_delivered(ids[s]) >= 0);
    backlog_entry_t e;
    TEST_ASSERT_FALSE(backlog_oldest(&backlog, &e)); /* nothing left on the racket */
}

static void test_clean_link_delivers_every_shot_once_in_order(void)
{
    make_shots(1);
    link_sm_connected(&link, true, now_ms);
    run(1000);
    expect_all_once();
    TEST_ASSERT_EQUAL_INT(0, duplicates);
    for (int s = 0; s < SHOTS; s++) TEST_ASSERT_EQUAL_UINT32(ids[s], delivered[s]); /* oldest first */
    TEST_ASSERT_EQUAL_UINT32(0, link.resends);
}

static void test_lost_chunk_is_re_requested(void)
{
    make_shots(1);
    drop_pkt_at = 11; /* chunk 10 of the first shot */
    link_sm_connected(&link, true, now_ms);
    run(1000);
    expect_all_once();
    TEST_ASSERT_EQUAL_UINT32(0, link.resends); /* repaired by RequestChunks, not by a full resend */
}

static void test_lost_ack_is_resent_and_deduplicated(void)
{
    make_shots(1);
    drop_ack_once = 1;
    link_sm_connected(&link, true, now_ms);
    run(2000);
    expect_all_once();
    TEST_ASSERT_EQUAL_INT(1, duplicates);
    TEST_ASSERT_EQUAL_UINT32(1, link.resends);
}

static void test_disconnect_mid_window_restarts_the_shot(void)
{
    make_shots(1);
    link_sm_connected(&link, true, now_ms);
    link_sm_poll(&link, now_ms);
    npkt = 20; /* only the first 20 packets got through */
    app_step(now_ms);
    link_sm_connected(&link, false, now_ms);
    run(5); /* disconnected: nothing is sent */
    TEST_ASSERT_EQUAL_INT(0, npkt);
    link_sm_connected(&link, true, now_ms);
    run(1000);
    expect_all_once();
}

static void test_hits_with_no_phone_survive_a_reboot(void)
{
    make_shots(1); /* phone away: every shot spills to flash */
    TEST_ASSERT_EQUAL_UINT32(0, backlog_stats(&backlog).ram);
    reboot_racket(); /* power off and on, then the phone connects */
    run(2000);
    expect_all_once();
    TEST_ASSERT_EQUAL_INT(0, duplicates);
}

static void test_racket_reboot_mid_delivery(void)
{
    link_sm_connected(&link, true, now_ms);
    make_shots(1); /* connected: up to SPILL_ABOVE newest shots wait in RAM */
    run(2);        /* the first two shots get through */
    TEST_ASSERT_EQUAL_INT(2, ndelivered);
    reboot_racket(); /* sudden power cut: shots still only in RAM are lost (documented in config.h) */
    run(2000);
    backlog_entry_t e;
    TEST_ASSERT_FALSE(backlog_oldest(&backlog, &e));
    TEST_ASSERT_EQUAL_INT(0, duplicates);
    TEST_ASSERT_TRUE(ndelivered >= SHOTS - RK_BACKLOG_SPILL_ABOVE); /* every flash shot arrived, once */
}

static void test_full_ble_queue_only_slows_delivery(void)
{
    make_shots(1);
    busy_every = 3;
    link_sm_connected(&link, true, now_ms);
    run(2000);
    expect_all_once();
}

/* pbt-findings.md #3: a record stored under an id that is not the one in its ShotSummary can never be completed
 * or acked by the app. It must be dropped and counted, and the shots behind it must still arrive. */
static void test_record_with_a_wrong_id_does_not_block_the_shots_behind_it(void)
{
    tb_shot_summary_t sum;
    memset(&sum, 0, sizeof sum);
    sum.shot_id = 0x00070001u;
    sum.window_samples = RK_WINDOW_SAMPLES;
    sum.impact_index = RK_WINDOW_PRE_SAMPLES;
    sum.window_chunks = LINK_CHUNKS;
    sum.analysis.tag = TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE;
    rk_scales_t sc = { 0.0047858f, 0.0012217f, 0.1021555f };
    int n = link_pack_shot(&sum, (const int16_t(*)[9])counts[0], &sc, payload, sizeof payload);
    TEST_ASSERT_TRUE(n > 0);
    /* the oldest record: summary id 0x00070001 stored under 0x00070003 (one flipped bit) */
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_put(&backlog, 0x00070003u, payload, (uint32_t)n));
    /* the next: a payload that is not a packed shot at all */
    memset(payload, 0xA5, 100);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_put(&backlog, 0x00070004u, payload, 100));
    for (int i = 0; i < 400; i++) backlog_service(&backlog, false, false);
    make_shots(1);
    link_sm_connected(&link, true, now_ms);
    run(1000);
    expect_all_once();
    TEST_ASSERT_EQUAL_INT(0, duplicates);
    TEST_ASSERT_EQUAL_UINT32(2, link.rejected);
    TEST_ASSERT_EQUAL_UINT32(2, backlog_stats(&backlog).crc_errors);
    TEST_ASSERT_EQUAL_UINT32(0, link.resends);
}

static void test_unknown_shots_and_bad_chunks_are_refused(void)
{
    make_shots(1);
    link_sm_connected(&link, true, now_ms);
    link_sm_poll(&link, now_ms);
    uint8_t bad = LINK_CHUNKS;
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_UNKNOWN_SHOT, link_sm_on_ack(&link, 0xDEAD));
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OUT_OF_RANGE, link_sm_on_request_chunks(&link, ids[0], &bad, 1));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_clean_link_delivers_every_shot_once_in_order);
    RUN_TEST(test_lost_chunk_is_re_requested);
    RUN_TEST(test_lost_ack_is_resent_and_deduplicated);
    RUN_TEST(test_disconnect_mid_window_restarts_the_shot);
    RUN_TEST(test_hits_with_no_phone_survive_a_reboot);
    RUN_TEST(test_racket_reboot_mid_delivery);
    RUN_TEST(test_full_ble_queue_only_slows_delivery);
    RUN_TEST(test_record_with_a_wrong_id_does_not_block_the_shots_behind_it);
    RUN_TEST(test_unknown_shots_and_bad_chunks_are_refused);
    return UNITY_END();
}
