/* Firmware task 1: the host build links core/ and the generated protocol exactly as the racket does, and the boot
 * Status the racket encodes decodes back with the firmware, protocol and core versions and no invented battery. */
#include "unity.h"

#include "fw_version.h"
#include "rk/version.h"
#include "tb_proto/tb_proto.h"

void setUp(void) {}
void tearDown(void) {}

static void test_boot_status_roundtrip(void)
{
    tb_status_t s = { 0 }, back;
    s.fw_major = FW_VERSION_MAJOR;
    s.fw_minor = FW_VERSION_MINOR;
    s.fw_patch = FW_VERSION_PATCH;
    s.protocol_major = TB_PROTO_MAJOR;
    s.protocol_minor = TB_PROTO_MINOR;
    s.core_version = (uint32_t)rk_core_version();
    s.battery.tag = TB_STATUS_BATTERY_NOT_FITTED;
    uint8_t buf[TB_STATUS_MAX_SIZE];
    size_t len = 0;
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_status_encode(&s, buf, sizeof buf, &len));
    TEST_ASSERT_TRUE(len <= TB_PROTO_MTU_PAYLOAD);
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_status_decode(&back, buf, len));
    TEST_ASSERT_EQUAL_UINT8(2, back.fw_major);
    TEST_ASSERT_EQUAL_INT(TB_OK, tb_check_compatible(&back));
    TEST_ASSERT_EQUAL_UINT32(rk_core_version(), back.core_version);
    TEST_ASSERT_EQUAL_INT(TB_STATUS_BATTERY_NOT_FITTED, back.battery.tag);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_boot_status_roundtrip);
    return UNITY_END();
}
