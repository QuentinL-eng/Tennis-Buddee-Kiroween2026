#include "unity.h"
#include "rk/version.h"

void setUp(void) {}
void tearDown(void) {}

static void test_version_packs_fields(void)
{
    unsigned long v = rk_core_version();
    TEST_ASSERT_EQUAL_UINT32(RK_CORE_VERSION_MAJOR, (v >> 16) & 0xff);
    TEST_ASSERT_EQUAL_UINT32(RK_CORE_VERSION_MINOR, (v >> 8) & 0xff);
    TEST_ASSERT_EQUAL_UINT32(RK_CORE_VERSION_PATCH, v & 0xff);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_version_packs_fields);
    return UNITY_END();
}
