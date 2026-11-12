/* Firmware task 6: power loss at every byte of a spill and of an ack, then reboot (FW-25).
 * Invariant after every cut: each record is either recovered intact or absent; nothing corrupt is ever delivered;
 * no shot appears twice; sequence numbers keep increasing. */
#include "unity.h"

#include <string.h>

#include "backlog.h"
#include "storage_fake.h"

#define FLASH_BYTES (64u * 1024u) /* 8 slots: enough here and fast to rescan thousands of times */
#define LEN 600u                   /* crosses three pages, so cuts land inside, between and across page writes */

static uint8_t mem[FLASH_BYTES];
static fake_flash_t f;
static backlog_t b;
static uint8_t payload[BACKLOG_MAX_PAYLOAD], got[BACKLOG_MAX_PAYLOAD];

void setUp(void) {}
void tearDown(void) {}

static void fill(uint32_t shot)
{
    for (uint32_t i = 0; i < LEN; i++) payload[i] = (uint8_t)(i ^ (shot * 13u));
}

/* Put shots 1..3 so the oldest spills, with power dying after `cut` programmed bytes. */
static void run_until_cut(uint32_t cut)
{
    TEST_ASSERT_TRUE(fake_flash_init(&f, mem, FLASH_BYTES, RK_FLASH_SECTOR_BYTES, RK_FLASH_PAGE_BYTES));
    backlog_init(&b, &f.storage);
    for (uint32_t shot = 1; shot <= 3; shot++) {
        fill(shot);
        backlog_put(&b, shot, payload, LEN);
    }
    fake_flash_cut_power_after(&f, cut);
    for (int i = 0; i < 200; i++) backlog_service(&b, false, true);
}

/* After reboot: everything recovered must be intact and unique. Returns how many records came back. */
static uint32_t check_after_reboot(void)
{
    fake_flash_power_on(&f);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage));
    uint32_t seen = 0, last_seq = 0;
    bool shot_seen[4] = { false };
    backlog_entry_t e;
    while (backlog_oldest(&b, &e)) {
        TEST_ASSERT_TRUE(e.shot_id >= 1 && e.shot_id <= 3);
        TEST_ASSERT_FALSE(shot_seen[e.shot_id]); /* never twice */
        shot_seen[e.shot_id] = true;
        TEST_ASSERT_TRUE(seen == 0 || e.seq > last_seq);
        last_seq = e.seq;
        fill(e.shot_id);
        TEST_ASSERT_EQUAL_INT((int)LEN, backlog_read(&b, e.seq, got, sizeof got));
        TEST_ASSERT_EQUAL_MEMORY(payload, got, LEN); /* never a corrupt payload */
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_ack(&b, e.seq));
        seen++;
    }
    TEST_ASSERT_TRUE(b.next_seq > last_seq);
    return seen;
}

static void test_power_loss_at_every_byte_of_a_spill(void)
{
    const uint32_t spill_bytes = 16u + LEN + 4u + 1u; /* header, payload, CRC, COMPLETE flag */
    uint32_t recovered = 0, lost = 0;
    for (uint32_t cut = 0; cut <= spill_bytes; cut++) {
        run_until_cut(cut);
        uint32_t n = check_after_reboot();
        TEST_ASSERT_TRUE(n <= 1); /* only shot 1 can have reached flash */
        if (n == 1) recovered++; else lost++;
        if (cut == spill_bytes) TEST_ASSERT_EQUAL_UINT32(1, n); /* every byte written: must survive */
        if (cut < spill_bytes) TEST_ASSERT_EQUAL_UINT32(0, n);  /* COMPLETE is the last byte: nothing half-done */
    }
    TEST_ASSERT_EQUAL_UINT32(1, recovered);
    TEST_ASSERT_EQUAL_UINT32(spill_bytes, lost);
}

static void test_torn_records_are_counted_and_reclaimed(void)
{
    run_until_cut(16u + 300u); /* header + half the payload */
    check_after_reboot();
    TEST_ASSERT_EQUAL_UINT32(1, backlog_stats(&b).torn);
    for (int i = 0; i < 10; i++) backlog_service(&b, true, true); /* idle: the torn slot is erased again */
    TEST_ASSERT_EQUAL_UINT32(FLASH_BYTES / RK_BACKLOG_SLOT_BYTES, backlog_stats(&b).flash_free);
}

static void test_power_loss_during_the_ack_write(void)
{
    run_until_cut(1000000u); /* no cut: shot 1 spills completely */
    backlog_entry_t e;
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    TEST_ASSERT_TRUE(e.in_flash);
    fake_flash_cut_power_after(&f, 0); /* the ACKED flag never reaches flash */
    TEST_ASSERT_EQUAL_INT(BACKLOG_ERR_STORAGE, backlog_ack(&b, e.seq));
    /* after reboot the record is offered again (the app deduplicates by shot id); it is intact */
    TEST_ASSERT_EQUAL_UINT32(1, check_after_reboot());
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_power_loss_at_every_byte_of_a_spill);
    RUN_TEST(test_torn_records_are_counted_and_reclaimed);
    RUN_TEST(test_power_loss_during_the_ack_write);
    return UNITY_END();
}
