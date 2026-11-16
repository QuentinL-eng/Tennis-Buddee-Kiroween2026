/* Firmware task 5: backlog record format, RAM slots, spill to flash (FW-21, FW-22, FW-23). */
#include "unity.h"

#include <string.h>

#include "backlog.h"
#include "storage_fake.h"

#define FLASH_BYTES (1024u * 1024u) /* the planned 1 MB backlog partition */
#define LEN 8136u                    /* encoded summary + scales + 448 x 9 int16 window */

static uint8_t mem[FLASH_BYTES];
static fake_flash_t f;
static backlog_t b;
static uint8_t payload[BACKLOG_MAX_PAYLOAD], got[BACKLOG_MAX_PAYLOAD];

static void fill(uint32_t shot)
{
    for (uint32_t i = 0; i < LEN; i++) payload[i] = (uint8_t)(i * 31u + shot * 7u);
}

static void put(uint32_t shot)
{
    fill(shot);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_put(&b, shot, payload, LEN));
}

/* Run service steps until no spill is in progress; every step must succeed (a page-crossing write would fail). */
static void drain_spills(bool idle)
{
    for (int i = 0; i < 100000 && (b.spilling || (backlog_stats(&b).ram > RK_BACKLOG_SPILL_ABOVE &&
                                                    backlog_stats(&b).flash_free > 0)); i++) {
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_service(&b, idle, true));
    }
}

static void expect_payload(uint32_t seq, uint32_t shot)
{
    fill(shot);
    TEST_ASSERT_EQUAL_INT((int)LEN, backlog_read(&b, seq, got, sizeof got));
    TEST_ASSERT_EQUAL_MEMORY(payload, got, LEN);
}

static uint32_t total_erases(void)
{
    uint32_t n = 0;
    for (uint32_t i = 0; i < FLASH_BYTES / RK_FLASH_SECTOR_BYTES; i++) n += f.erase_count[i];
    return n;
}

void setUp(void)
{
    TEST_ASSERT_TRUE(fake_flash_init(&f, mem, FLASH_BYTES, RK_FLASH_SECTOR_BYTES, RK_FLASH_PAGE_BYTES));
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage));
}
void tearDown(void) {}

static void test_record_fits_a_slot_and_capacity_is_at_least_117(void)
{
    TEST_ASSERT_TRUE(LEN <= BACKLOG_MAX_PAYLOAD);
    backlog_stats_t s = backlog_stats(&b);
    TEST_ASSERT_EQUAL_UINT32(128, s.flash_slots);
    TEST_ASSERT_EQUAL_UINT32(128, s.flash_free);
}

static void test_ram_records_come_out_oldest_first(void)
{
    put(10);
    put(11);
    backlog_entry_t e;
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    TEST_ASSERT_EQUAL_UINT32(1, e.seq);
    TEST_ASSERT_EQUAL_UINT32(10, e.shot_id);
    TEST_ASSERT_FALSE(e.in_flash);
    expect_payload(1, 10);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_ack(&b, 1));
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    TEST_ASSERT_EQUAL_UINT32(11, e.shot_id);
    TEST_ASSERT_EQUAL_INT(BACKLOG_ERR_UNKNOWN, backlog_ack(&b, 1));
}

static void test_spill_moves_the_oldest_record_to_flash_page_by_page(void)
{
    put(1);
    put(2);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_service(&b, false, true));
    TEST_ASSERT_EQUAL_UINT32(0, f.writes); /* at most SPILL_ABOVE records wait: no flash use */
    put(3);
    drain_spills(false);
    backlog_stats_t s = backlog_stats(&b);
    TEST_ASSERT_EQUAL_UINT32(1, s.flash);
    TEST_ASSERT_EQUAL_UINT32(2, s.ram);
    TEST_ASSERT_TRUE(f.writes >= LEN / RK_FLASH_PAGE_BYTES); /* one page per service call */
    backlog_entry_t e;
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    TEST_ASSERT_TRUE(e.in_flash);
    TEST_ASSERT_EQUAL_UINT32(1, e.shot_id);
    expect_payload(e.seq, 1);
}

static void test_erase_happens_only_when_idle(void)
{
    put(1);
    put(2);
    put(3);
    drain_spills(false);
    backlog_entry_t e;
    backlog_oldest(&b, &e);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_ack(&b, e.seq)); /* flash slot becomes erasable */
    for (int i = 0; i < 50; i++) backlog_service(&b, false, true);
    TEST_ASSERT_EQUAL_UINT32(0, total_erases());
    backlog_service(&b, true, true);
    backlog_service(&b, true, true);
    TEST_ASSERT_EQUAL_UINT32(2, total_erases()); /* one slot = two sectors, one per idle call */
    TEST_ASSERT_EQUAL_UINT32(128, backlog_stats(&b).flash_free);
}

static void test_fills_all_128_slots_then_counts_drops(void)
{
    uint32_t shot = 0;
    while (backlog_stats(&b).flash < 128) {
        put(shot++);
        drain_spills(false);
    }
    while (backlog_stats(&b).ram < RK_BACKLOG_RAM_SLOTS) put(shot++);
    fill(999);
    TEST_ASSERT_EQUAL_INT(BACKLOG_ERR_FULL, backlog_put(&b, 999, payload, LEN));
    backlog_stats_t s = backlog_stats(&b);
    TEST_ASSERT_EQUAL_UINT32(128, s.flash);
    TEST_ASSERT_EQUAL_UINT32(1, s.dropped);
    /* oldest first across flash and RAM */
    backlog_entry_t e;
    for (uint32_t want = 0; want < 128 + RK_BACKLOG_RAM_SLOTS; want++) {
        TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
        TEST_ASSERT_EQUAL_UINT32(want, e.shot_id);
        expect_payload(e.seq, want);
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_ack(&b, e.seq));
    }
    TEST_ASSERT_FALSE(backlog_oldest(&b, &e));
}

static void test_corrupt_record_is_skipped_and_counted_after_reboot(void)
{
    put(1);
    put(2);
    put(3);
    drain_spills(false);
    uint8_t *byte = &mem[BACKLOG_HEADER_BYTES + 100];
    TEST_ASSERT_NOT_EQUAL(0, *byte);
    *byte &= (uint8_t)(*byte - 1u); /* clear its lowest set bit: a real flipped bit in the stored payload */
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage));
    backlog_stats_t s = backlog_stats(&b);
    TEST_ASSERT_EQUAL_UINT32(1, s.crc_errors);
    TEST_ASSERT_EQUAL_UINT32(0, s.flash);
}

/* pbt-findings.md #2 and #3: one flipped bit anywhere in the 20 header bytes of a stored record. Whatever happens,
 * the record is delivered intact under its own shot id or it is counted; it never vanishes, and it never comes back
 * with another id, sequence or length. The other two records are untouched. */
static void test_any_flipped_header_bit_is_delivered_intact_or_counted(void)
{
    static uint8_t clean[RK_BACKLOG_SLOT_BYTES];
    put(1);
    put(2);
    put(3);
    drain_spills(false);
    for (int i = 0; i < 100 && backlog_stats(&b).ram > 0; i++) backlog_service(&b, false, false);
    TEST_ASSERT_EQUAL_UINT32(3, backlog_stats(&b).flash);
    memcpy(clean, mem, sizeof clean); /* slot 0 holds shot 1 */
    uint32_t survived = 0, counted = 0;
    for (uint32_t bit = 0; bit < 20u * 8u; bit++) {
        memcpy(mem, clean, sizeof clean);
        mem[bit / 8u] ^= (uint8_t)(1u << (bit % 8u));
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage));
        const backlog_stats_t s = backlog_stats(&b);
        bool seen[4] = { false };
        backlog_entry_t e;
        while (backlog_oldest(&b, &e)) {
            TEST_ASSERT_TRUE_MESSAGE(e.shot_id >= 1 && e.shot_id <= 3 && !seen[e.shot_id], "a record with a wrong id");
            seen[e.shot_id] = true;
            expect_payload(e.seq, e.shot_id);
            b.slots[e.shot_id - 1u].state = SLOT_ERASABLE; /* take it off the list without writing to flash */
        }
        TEST_ASSERT_TRUE(seen[2] && seen[3]);
        if (seen[1]) {
            survived++;
        } else {
            TEST_ASSERT_TRUE_MESSAGE(s.crc_errors + s.torn >= 1, "a record vanished without being counted");
            counted++;
        }
    }
    TEST_ASSERT_EQUAL_UINT32(160, survived + counted);
    TEST_ASSERT_EQUAL_UINT32(7, survived); /* 7 of the 8 flags bits: the CRC still vouches for the record */
}

static void test_one_flipped_flag_bit_never_acks_a_record(void)
{
    put(1);
    for (int i = 0; i < 100 && backlog_stats(&b).ram > 0; i++) backlog_service(&b, false, false);
    const uint8_t complete = mem[3];
    for (int bit = 0; bit < 8; bit++) {
        mem[3] = (uint8_t)(complete ^ (1u << bit));
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage));
        const backlog_stats_t s = backlog_stats(&b);
        TEST_ASSERT_EQUAL_UINT32(1, s.flash + s.torn + s.crc_errors);
    }
    mem[3] = complete;
}

static void test_acked_record_stays_acked_after_reboot(void)
{
    put(1);
    for (int i = 0; i < 100 && backlog_stats(&b).ram > 0; i++) backlog_service(&b, false, false);
    backlog_entry_t e;
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_ack(&b, e.seq));
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage));
    const backlog_stats_t s = backlog_stats(&b);
    TEST_ASSERT_EQUAL_UINT32(0, s.flash);
    TEST_ASSERT_EQUAL_UINT32(0, s.crc_errors + s.torn); /* an acked record is not an error */
    TEST_ASSERT_EQUAL_UINT32(e.seq + 1u, b.next_seq);
}

static void test_record_of_another_format_version_is_counted(void)
{
    put(1);
    for (int i = 0; i < 100 && backlog_stats(&b).ram > 0; i++) backlog_service(&b, false, false);
    mem[2] = 1; /* written by firmware with format version 1 (bits only clear: 2 -> 0 here would also do) */
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage));
    TEST_ASSERT_EQUAL_UINT32(0, backlog_stats(&b).flash);
    TEST_ASSERT_EQUAL_UINT32(1, backlog_stats(&b).crc_errors);
    for (int i = 0; i < 10; i++) backlog_service(&b, true, true); /* and its slot is reclaimed */
    TEST_ASSERT_EQUAL_UINT32(FLASH_BYTES / RK_BACKLOG_SLOT_BYTES, backlog_stats(&b).flash_free);
}

static void test_reject_drops_and_counts(void)
{
    put(1);
    put(2);
    backlog_entry_t e;
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_reject(&b, e.seq));
    TEST_ASSERT_EQUAL_UINT32(1, backlog_stats(&b).crc_errors);
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    TEST_ASSERT_EQUAL_UINT32(2, e.shot_id);
    TEST_ASSERT_EQUAL_INT(BACKLOG_ERR_UNKNOWN, backlog_reject(&b, 999));
    TEST_ASSERT_EQUAL_UINT32(1, backlog_stats(&b).crc_errors);
}

static void test_with_no_link_every_record_spills(void)
{
    put(1); /* a single hit with no phone around */
    for (int i = 0; i < 100 && backlog_stats(&b).ram > 0; i++) {
        TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_service(&b, false, false));
    }
    TEST_ASSERT_EQUAL_UINT32(0, backlog_stats(&b).ram);
    TEST_ASSERT_EQUAL_UINT32(1, backlog_stats(&b).flash);
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage)); /* power off and on */
    backlog_entry_t e;
    TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
    expect_payload(e.seq, 1);
}

static void test_reboot_recovers_unacked_flash_records_in_order(void)
{
    for (uint32_t shot = 0; shot < 6; shot++) {
        put(shot);
        drain_spills(false);
    }
    backlog_entry_t e;
    backlog_oldest(&b, &e);
    backlog_ack(&b, e.seq); /* shot 0 delivered */
    uint32_t seq_before = b.next_seq;
    TEST_ASSERT_EQUAL_INT(BACKLOG_OK, backlog_init(&b, &f.storage)); /* reboot: RAM records are gone */
    backlog_stats_t s = backlog_stats(&b);
    TEST_ASSERT_EQUAL_UINT32(0, s.ram);
    uint32_t in_flash = s.flash;
    TEST_ASSERT_TRUE(in_flash >= 3);
    for (uint32_t want = 1; want <= in_flash; want++) {
        TEST_ASSERT_TRUE(backlog_oldest(&b, &e));
        TEST_ASSERT_EQUAL_UINT32(want, e.shot_id);
        expect_payload(e.seq, want);
        backlog_ack(&b, e.seq);
    }
    TEST_ASSERT_TRUE(b.next_seq <= seq_before && b.next_seq > in_flash); /* continues after the last flash seq */
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_record_fits_a_slot_and_capacity_is_at_least_117);
    RUN_TEST(test_ram_records_come_out_oldest_first);
    RUN_TEST(test_spill_moves_the_oldest_record_to_flash_page_by_page);
    RUN_TEST(test_erase_happens_only_when_idle);
    RUN_TEST(test_fills_all_128_slots_then_counts_drops);
    RUN_TEST(test_corrupt_record_is_skipped_and_counted_after_reboot);
    RUN_TEST(test_any_flipped_header_bit_is_delivered_intact_or_counted);
    RUN_TEST(test_one_flipped_flag_bit_never_acks_a_record);
    RUN_TEST(test_acked_record_stays_acked_after_reboot);
    RUN_TEST(test_record_of_another_format_version_is_counted);
    RUN_TEST(test_reject_drops_and_counts);
    RUN_TEST(test_with_no_link_every_record_spills);
    RUN_TEST(test_reboot_recovers_unacked_flash_records_in_order);
    return UNITY_END();
}
