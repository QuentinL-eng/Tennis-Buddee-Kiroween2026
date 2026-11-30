/* Firmware task 17: every control command gets one CommandResponse with its seq (FW-17..FW-20). */
#include <string.h>

#include "unity.h"

#include "commands.h"
#include "kvstore_fake.h"

static kv_fake_t kv;
static backlog_t backlog;
static link_sm_t link;
static fwconfig_t cfg;
static shots_clock_t clk;
static cmd_ctx_t ctx;
static uint8_t buf[64];
static size_t n;
static int sent;
static uint8_t payload[BACKLOG_MAX_PAYLOAD];
static int16_t counts[RK_WINDOW_SAMPLES][9];

static int tx(void *c, const uint8_t *m, size_t len)
{
    (void)c; (void)m; (void)len;
    sent++;
    return 0;
}

void setUp(void)
{
    kv_fake_init(&kv);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&backlog, NULL));
    const link_tx_t t = { tx, NULL };
    link_sm_init(&link, &backlog, &t);
    fwconfig_load(&cfg, &kv.kv);
    memset(&clk, 0, sizeof clk);
    ctx = (cmd_ctx_t){ .link = &link, .config = &cfg, .kv = &kv.kv, .clock = &clk, .mode = TB_MODE_PRODUCTION };
    sent = 0;
}
void tearDown(void) {}

static cmd_result_t run(void)
{
    cmd_result_t r;
    cmd_handle(&ctx, buf, n, 5000, &r);
    return r;
}

static void test_set_time_sets_the_clock(void)
{
    const tb_set_time_t m = { .seq = 9, .unix_ms = 1762900000000ull };
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_set_time_encode(&m, buf, sizeof buf, &n));
    const cmd_result_t r = run();
    TEST_ASSERT_EQUAL_UINT8(9, r.resp.seq);
    TEST_ASSERT_EQUAL_UINT8(TB_MSG_SET_TIME, r.resp.command_id);
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, r.resp.result);
    TEST_ASSERT_TRUE(clk.time_set);
    TEST_ASSERT_EQUAL_UINT32(5000, clk.uptime_ms_at_set);
}

static void test_shot_config_is_stored_and_bad_one_refused(void)
{
    tb_set_shot_config_t m = cfg.msg;
    m.seq = 3;
    m.handedness = TB_HANDEDNESS_LEFT;
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_set_shot_config_encode(&m, buf, sizeof buf, &n));
    cmd_result_t r = run();
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, r.resp.result);
    TEST_ASSERT_TRUE(r.config_changed);
    TEST_ASSERT_EQUAL_INT(TB_HANDEDNESS_LEFT, cfg.msg.handedness);
    m.config_version = 99; /* a version this firmware does not speak */
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_set_shot_config_encode(&m, buf, sizeof buf, &n));
    r = run();
    TEST_ASSERT_NOT_EQUAL(TB_COMMAND_RESULT_OK, r.resp.result);
    TEST_ASSERT_FALSE(r.config_changed);
}

/* FW-17, capture CAP-37: raw_debug is a real mode now, production the default, nothing else exists. */
static void test_set_mode_switches_between_production_and_raw_debug_and_refuses_the_rest(void)
{
    TEST_ASSERT_EQUAL_INT(TB_MODE_PRODUCTION, ctx.mode);
    tb_set_mode_t m = { .seq = 1, .mode = TB_MODE_RAW_DEBUG };
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_set_mode_encode(&m, buf, sizeof buf, &n));
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, run().resp.result);
    TEST_ASSERT_EQUAL_INT(TB_MODE_RAW_DEBUG, ctx.mode);
    m.mode = TB_MODE_PRODUCTION;
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_set_mode_encode(&m, buf, sizeof buf, &n));
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, run().resp.result);
    TEST_ASSERT_EQUAL_INT(TB_MODE_PRODUCTION, ctx.mode);
    /* the encoder will not write a value that is not a mode, so build the bytes by hand: id, seq, mode 7 */
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_set_mode_encode(&m, buf, sizeof buf, &n));
    TEST_ASSERT_EQUAL_UINT(3, n);
    buf[2] = 7;
    const tb_command_result_t r = run().resp.result;
    TEST_ASSERT_TRUE(r != TB_COMMAND_RESULT_OK);
    TEST_ASSERT_EQUAL_INT(TB_MODE_PRODUCTION, ctx.mode);
}

static void test_ack_frees_the_shot_and_unknown_shot_is_said(void)
{
    tb_shot_summary_t s = { .shot_id = 77, .window_samples = RK_WINDOW_SAMPLES, .impact_index = RK_WINDOW_PRE_SAMPLES,
                            .window_chunks = LINK_CHUNKS };
    const rk_scales_t sc = { 0.001f, 0.001f, 0.01f };
    const int len = link_pack_shot(&s, (const int16_t(*)[9])counts, &sc, payload, sizeof payload);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_put(&backlog, 77, payload, (uint32_t)len));
    link_sm_connected(&link, true, 0);
    link_sm_poll(&link, 0);
    TEST_ASSERT_TRUE(sent > 0);
    tb_ack_shot_t a = { .seq = 4, .shot_id = 78 };
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_ack_shot_encode(&a, buf, sizeof buf, &n));
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_UNKNOWN_SHOT, run().resp.result);
    a.shot_id = 77;
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_ack_shot_encode(&a, buf, sizeof buf, &n));
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, run().resp.result);
    TEST_ASSERT_EQUAL_UINT32(0, backlog_stats(&backlog).ram);
}

static void test_crash_log_and_reboot_requests(void)
{
    tb_read_crash_log_t c = { .seq = 5 };
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_read_crash_log_encode(&c, buf, sizeof buf, &n));
    cmd_result_t r = run();
    TEST_ASSERT_TRUE(r.send_crash_log);
    TEST_ASSERT_EQUAL_INT(TB_CRASH_LOG_ENTRY_EMPTY, r.crash_log.entry.tag);
    TEST_ASSERT_FALSE(r.reboot);
    tb_reboot_t b = { .seq = 6 };
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_reboot_encode(&b, buf, sizeof buf, &n));
    r = run();
    TEST_ASSERT_TRUE(r.reboot);
    TEST_ASSERT_EQUAL_UINT8(6, r.resp.seq);
}

static void test_garbage_and_non_commands_answer_out_of_range(void)
{
    n = 0;
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OUT_OF_RANGE, run().resp.result);
    const uint8_t status_msg[3] = { TB_MSG_STATUS, 1, 2 }; /* a racket->app message written to control */
    memcpy(buf, status_msg, 3);
    n = 3;
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OUT_OF_RANGE, run().resp.result);
    const uint8_t short_time[3] = { TB_MSG_SET_TIME, 7, 0 }; /* truncated */
    memcpy(buf, short_time, 3);
    const cmd_result_t r = run();
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OUT_OF_RANGE, r.resp.result);
    TEST_ASSERT_EQUAL_UINT8(7, r.resp.seq); /* still answered with its seq */
    TEST_ASSERT_FALSE(clk.time_set);
    buf[0] = 0x4F; /* unknown control id */
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OUT_OF_RANGE, run().resp.result);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_set_time_sets_the_clock);
    RUN_TEST(test_shot_config_is_stored_and_bad_one_refused);
    RUN_TEST(test_set_mode_switches_between_production_and_raw_debug_and_refuses_the_rest);
    RUN_TEST(test_ack_frees_the_shot_and_unknown_shot_is_said);
    RUN_TEST(test_crash_log_and_reboot_requests);
    RUN_TEST(test_garbage_and_non_commands_answer_out_of_range);
    return UNITY_END();
}
