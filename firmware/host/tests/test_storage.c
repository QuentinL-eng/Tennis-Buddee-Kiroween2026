/* Firmware task 4: storage interface + strict fake flash (FW-24). */
#include "unity.h"

#include <string.h>

#include "storage_fake.h"

#define SECTOR 4096u
#define PAGE 256u
#define SIZE (8u * SECTOR)

static uint8_t mem[SIZE];
static fake_flash_t f;

void setUp(void) { TEST_ASSERT_TRUE(fake_flash_init(&f, mem, SIZE, SECTOR, PAGE)); }
void tearDown(void) {}

static void test_starts_erased(void)
{
    uint8_t b[16];
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_read(&f.storage, 100, b, sizeof b));
    for (size_t i = 0; i < sizeof b; i++) TEST_ASSERT_EQUAL_HEX8(0xFF, b[i]);
}

static void test_write_clears_bits_and_reads_back(void)
{
    const uint8_t data[4] = { 0x12, 0x34, 0x56, 0x78 };
    uint8_t b[4];
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_write(&f.storage, 8, data, 4));
    storage_read(&f.storage, 8, b, 4);
    TEST_ASSERT_EQUAL_MEMORY(data, b, 4);
    const uint8_t more[1] = { 0x10 }; /* only clears bits of 0x12: allowed */
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_write(&f.storage, 8, more, 1));
}

static void test_setting_a_zero_bit_back_to_one_fails_until_erase(void)
{
    const uint8_t zero = 0x00, one = 0x01;
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_write(&f.storage, 0, &zero, 1));
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_NOT_ERASED, storage_write(&f.storage, 0, &one, 1));
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_erase_sector(&f.storage, 0));
    uint8_t b;
    storage_read(&f.storage, 0, &b, 1);
    TEST_ASSERT_EQUAL_HEX8(0xFF, b);
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_write(&f.storage, 0, &one, 1));
    TEST_ASSERT_EQUAL_UINT32(1, f.erase_count[0]);
}

static void test_alignment_and_bounds(void)
{
    uint8_t buf[PAGE] = { 0 };
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_write(&f.storage, PAGE, buf, PAGE));           /* exactly one page */
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_ALIGN, storage_write(&f.storage, PAGE + 1, buf, PAGE)); /* crosses a page */
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_ALIGN, storage_erase_sector(&f.storage, 100));
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_RANGE, storage_write(&f.storage, SIZE - 2, buf, 4));
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_RANGE, storage_read(&f.storage, SIZE, buf, 1));
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_RANGE, storage_erase_sector(&f.storage, SIZE));
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_RANGE, storage_read(&f.storage, 0xFFFFFFF0u, buf, 32)); /* no wrap-around */
}

static void test_power_cut_leaves_a_partial_write(void)
{
    uint8_t data[8], b[8];
    memset(data, 0x00, sizeof data);
    fake_flash_cut_power_after(&f, 3);
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_IO, storage_write(&f.storage, 0, data, 8));
    TEST_ASSERT_EQUAL_INT(STORAGE_ERR_IO, storage_erase_sector(&f.storage, 0)); /* still dead */
    storage_read(&f.storage, 0, b, 8);
    const uint8_t expect[8] = { 0, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF };
    TEST_ASSERT_EQUAL_MEMORY(expect, b, 8);
    fake_flash_power_on(&f); /* reboot: contents survive */
    TEST_ASSERT_EQUAL_INT(STORAGE_OK, storage_erase_sector(&f.storage, 0));
}

static void test_init_rejects_bad_geometry(void)
{
    fake_flash_t g;
    TEST_ASSERT_FALSE(fake_flash_init(&g, mem, SIZE + 1, SECTOR, PAGE));
    TEST_ASSERT_FALSE(fake_flash_init(&g, mem, SIZE, SECTOR, 300));
    TEST_ASSERT_FALSE(fake_flash_init(&g, NULL, SIZE, SECTOR, PAGE));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_starts_erased);
    RUN_TEST(test_write_clears_bits_and_reads_back);
    RUN_TEST(test_setting_a_zero_bit_back_to_one_fails_until_erase);
    RUN_TEST(test_alignment_and_bounds);
    RUN_TEST(test_power_cut_leaves_a_partial_write);
    RUN_TEST(test_init_rejects_bad_geometry);
    return UNITY_END();
}
