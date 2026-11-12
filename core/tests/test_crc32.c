/* CRC-32 against the standard check value and the incremental form. */
#include "unity.h"
#include "rk/crc32.h"

void setUp(void) {}
void tearDown(void) {}

static void test_check_value(void)
{
    TEST_ASSERT_EQUAL_HEX32(0xCBF43926u, rk_crc32("123456789", 9)); /* the CRC-32/ISO-HDLC check value */
    TEST_ASSERT_EQUAL_HEX32(0x00000000u, rk_crc32("", 0));
}

static void test_incremental_equals_whole(void)
{
    const char *s = "The quick brown fox jumps over the lazy dog";
    uint32_t whole = rk_crc32(s, 43);
    uint32_t inc = rk_crc32_update(0, s, 10);
    inc = rk_crc32_update(inc, s + 10, 33);
    TEST_ASSERT_EQUAL_HEX32(0x414FA339u, whole);
    TEST_ASSERT_EQUAL_HEX32(whole, inc);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_check_value);
    RUN_TEST(test_incremental_equals_whole);
    return UNITY_END();
}
