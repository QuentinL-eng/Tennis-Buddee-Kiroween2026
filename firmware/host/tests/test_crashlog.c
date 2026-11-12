/* Firmware task 19: reset reason, boot counter and crash log across simulated reboots (FW-26, FW-27). */
#include <string.h>

#include "unity.h"

#include "crashlog.h"
#include "kvstore_fake.h"

static kv_fake_t kv;
static crash_heartbeat_t hb; /* stands in for RTC no-init memory: kept across a "reset" */

void setUp(void)
{
    kv_fake_init(&kv);
    memset(&hb, 0, sizeof hb);
}
void tearDown(void) {}

static crash_boot_t boot(tb_reset_reason_t r, const crash_dump_t *d)
{
    crash_boot_t b;
    TEST_ASSERT_EQUAL_INT(KV_OK, crashlog_boot(&kv.kv, r, &hb, d, &b));
    return b;
}

static void test_idf_reasons_map_by_number_and_late_ones_fold(void)
{
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_POWER_ON, crashlog_reason_from_idf(1));
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_PANIC, crashlog_reason_from_idf(4));
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_TASK_WATCHDOG, crashlog_reason_from_idf(6));
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_BROWNOUT, crashlog_reason_from_idf(9));
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_UNKNOWN, crashlog_reason_from_idf(10)); /* SDIO */
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_EXTERNAL, crashlog_reason_from_idf(11)); /* USB serial/JTAG */
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_BROWNOUT, crashlog_reason_from_idf(14)); /* power glitch */
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_PANIC, crashlog_reason_from_idf(15));    /* CPU lockup */
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_UNKNOWN, crashlog_reason_from_idf(-1));
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_UNKNOWN, crashlog_reason_from_idf(99));
}

static void test_boot_count_survives_reboots(void)
{
    TEST_ASSERT_EQUAL_UINT32(1, boot(TB_RESET_REASON_POWER_ON, NULL).boot_count);
    TEST_ASSERT_EQUAL_UINT32(2, boot(TB_RESET_REASON_SOFTWARE, NULL).boot_count);
    crash_boot_t b = boot(TB_RESET_REASON_EXTERNAL, NULL);
    TEST_ASSERT_EQUAL_UINT32(3, b.boot_count);
    TEST_ASSERT_FALSE(b.crash_log_available); /* normal resets write no record */
    TEST_ASSERT_FALSE(b.recorded);
}

static void test_panic_records_task_pc_uptime_and_the_crashed_boot(void)
{
    boot(TB_RESET_REASON_POWER_ON, NULL);
    crashlog_heartbeat(&hb, 61000); /* the running firmware, a minute in */
    const crash_dump_t d = { .valid = true, .task = "pipeline", .pc = 0x42001234u };
    crash_boot_t b = boot(TB_RESET_REASON_PANIC, &d);
    TEST_ASSERT_TRUE(b.recorded);
    TEST_ASSERT_TRUE(b.crash_log_available);
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_PANIC, b.reason);
    tb_crash_log_t log;
    TEST_ASSERT_EQUAL_INT(KV_OK, crashlog_read(&kv.kv, &log));
    TEST_ASSERT_EQUAL_INT(TB_CRASH_LOG_ENTRY_RECORD, log.entry.tag);
    const tb_crash_log_entry_record_t *r = &log.entry.as.record;
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_PANIC, r->reason);
    TEST_ASSERT_EQUAL_STRING("pipeline", (const char *)r->task_name);
    TEST_ASSERT_EQUAL_HEX32(0x42001234u, r->pc);
    TEST_ASSERT_EQUAL_UINT32(61000, r->uptime_ms);
    TEST_ASSERT_EQUAL_UINT32(1, r->boot_count); /* boot 1 crashed; this is boot 2 */
}

static void test_record_stays_until_the_next_abnormal_reset(void)
{
    crashlog_heartbeat(&hb, 5000);
    boot(TB_RESET_REASON_TASK_WATCHDOG, NULL);
    crash_boot_t b = boot(TB_RESET_REASON_SOFTWARE, NULL);
    TEST_ASSERT_TRUE(b.crash_log_available);
    TEST_ASSERT_FALSE(b.recorded);
    tb_crash_log_t log;
    crashlog_read(&kv.kv, &log);
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_TASK_WATCHDOG, log.entry.as.record.reason);
    boot(TB_RESET_REASON_BROWNOUT, NULL);
    crashlog_read(&kv.kv, &log);
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_BROWNOUT, log.entry.as.record.reason);
    TEST_ASSERT_EQUAL_UINT32(2, log.entry.as.record.boot_count); /* boot 2 browned out; boot 3 recorded it */
}

static void test_unknowns_are_marked_not_guessed(void)
{
    /* brown-out after a power dip: RTC memory is random and there is no core dump */
    hb.magic = 0x54424842u;
    hb.uptime_ms = 1234;
    hb.check = 0xDEADBEEFu;
    boot(TB_RESET_REASON_BROWNOUT, NULL);
    tb_crash_log_t log;
    crashlog_read(&kv.kv, &log);
    TEST_ASSERT_EQUAL_UINT32(CRASHLOG_UPTIME_UNKNOWN, log.entry.as.record.uptime_ms);
    TEST_ASSERT_EQUAL_HEX32(0, log.entry.as.record.pc);
    TEST_ASSERT_EQUAL_UINT8(0, log.entry.as.record.task_name[0]);
}

static void test_heartbeat_is_used_once(void)
{
    crashlog_heartbeat(&hb, 9000);
    boot(TB_RESET_REASON_SOFTWARE, NULL); /* a clean reboot clears it */
    boot(TB_RESET_REASON_PANIC, NULL);    /* crash before the new firmware wrote one */
    tb_crash_log_t log;
    crashlog_read(&kv.kv, &log);
    TEST_ASSERT_EQUAL_UINT32(CRASHLOG_UPTIME_UNKNOWN, log.entry.as.record.uptime_ms);
}

static void test_long_task_name_is_cut_and_terminated(void)
{
    crash_dump_t d = { .valid = true, .pc = 1 };
    memset(d.task, 'x', sizeof d.task); /* no terminator */
    boot(TB_RESET_REASON_PANIC, &d);
    tb_crash_log_t log;
    crashlog_read(&kv.kv, &log);
    TEST_ASSERT_EQUAL_UINT8(0, log.entry.as.record.task_name[15]);
    TEST_ASSERT_EQUAL_size_t(15, strlen((const char *)log.entry.as.record.task_name));
}

static void test_empty_log_and_broken_storage(void)
{
    tb_crash_log_t log;
    TEST_ASSERT_EQUAL_INT(KV_OK, crashlog_read(&kv.kv, &log));
    TEST_ASSERT_EQUAL_INT(TB_CRASH_LOG_ENTRY_EMPTY, log.entry.tag);
    kv.fail_writes = 1;
    crash_boot_t b;
    TEST_ASSERT_EQUAL_INT(KV_ERR, crashlog_boot(&kv.kv, TB_RESET_REASON_PANIC, &hb, NULL, &b));
    TEST_ASSERT_EQUAL_INT(TB_RESET_REASON_PANIC, b.reason); /* the reason is still reported in status */
    TEST_ASSERT_FALSE(b.recorded);
    TEST_ASSERT_FALSE(b.crash_log_available);
}

static void test_damaged_record_reads_as_none(void)
{
    const uint8_t junk[3] = { 0x22, 7, 1 }; /* right id, bad tag, truncated */
    kv.kv.set(kv.kv.ctx, "crash", junk, sizeof junk);
    tb_crash_log_t log;
    TEST_ASSERT_EQUAL_INT(KV_ERR, crashlog_read(&kv.kv, &log));
    TEST_ASSERT_EQUAL_INT(TB_CRASH_LOG_ENTRY_EMPTY, log.entry.tag);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_idf_reasons_map_by_number_and_late_ones_fold);
    RUN_TEST(test_boot_count_survives_reboots);
    RUN_TEST(test_panic_records_task_pc_uptime_and_the_crashed_boot);
    RUN_TEST(test_record_stays_until_the_next_abnormal_reset);
    RUN_TEST(test_unknowns_are_marked_not_guessed);
    RUN_TEST(test_heartbeat_is_used_once);
    RUN_TEST(test_long_task_name_is_cut_and_terminated);
    RUN_TEST(test_empty_log_and_broken_storage);
    RUN_TEST(test_damaged_record_reads_as_none);
    return UNITY_END();
}
