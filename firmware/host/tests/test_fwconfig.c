/* Firmware task 7: shot config validated, persisted with version + CRC, restored after reboot (FW-19). */
#include "unity.h"

#include <string.h>

#include "fwconfig.h"
#include "kvstore_fake.h"
#include "rk/config.h"
#include "rk/crc32.h"

static kv_fake_t kv;
static fwconfig_t cfg;

void setUp(void) { kv_fake_init(&kv); }
void tearDown(void) {}

static tb_set_shot_config_t left_handed(void)
{
    fwconfig_t d;
    fwconfig_defaults(&d);
    tb_set_shot_config_t m = d.msg;
    m.seq = 42;
    m.handedness = TB_HANDEDNESS_LEFT;
    tb_set_shot_config_swing_radius_set_si(&m, 1.07f);
    m.swing_radius_provenance = TB_PROVENANCE_FITTED;
    return m;
}

static void test_defaults_come_from_core_config(void)
{
    TEST_ASSERT_EQUAL_INT(FWCONFIG_DEFAULTS_NONE, fwconfig_load(&cfg, &kv.kv));
    const float m[9] = RK_DEFAULT_SENSOR_TO_RACKET;
    for (int i = 0; i < 9; i++) TEST_ASSERT_FLOAT_WITHIN(1e-4f, m[i], cfg.matrix[i]);
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, RK_SWING_RADIUS_M, tb_set_shot_config_swing_radius_si(&cfg.msg));
    TEST_ASSERT_EQUAL_INT(TB_PROVENANCE_ASSUMED, cfg.msg.swing_radius_provenance);
    TEST_ASSERT_EQUAL_INT(TB_HANDEDNESS_RIGHT, cfg.msg.handedness);
    TEST_ASSERT_EQUAL_HEX32(fwconfig_crc(&cfg.msg), cfg.crc);
}

static void test_apply_persists_and_survives_reboot(void)
{
    fwconfig_load(&cfg, &kv.kv);
    tb_set_shot_config_t m = left_handed();
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OK, fwconfig_apply(&cfg, &m, &kv.kv));
    TEST_ASSERT_EQUAL_INT(TB_HANDEDNESS_LEFT, cfg.msg.handedness);
    uint32_t crc = cfg.crc;
    fwconfig_t after;
    TEST_ASSERT_EQUAL_INT(FWCONFIG_FROM_STORE, fwconfig_load(&after, &kv.kv)); /* "reboot" */
    TEST_ASSERT_EQUAL_HEX32(crc, after.crc);
    TEST_ASSERT_EQUAL_INT(TB_HANDEDNESS_LEFT, after.msg.handedness);
    TEST_ASSERT_EQUAL_INT(TB_PROVENANCE_FITTED, after.msg.swing_radius_provenance);
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, 1.07f, tb_set_shot_config_swing_radius_si(&after.msg));
}

static void test_crc_ignores_the_command_seq(void)
{
    tb_set_shot_config_t a = left_handed(), b = left_handed();
    a.seq = 1;
    b.seq = 200;
    TEST_ASSERT_EQUAL_HEX32(fwconfig_crc(&a), fwconfig_crc(&b));
    /* and it is exactly rk_crc32 of the encoded message with seq = 0, so the app can compute it */
    uint8_t buf[TB_SET_SHOT_CONFIG_MAX_SIZE];
    size_t len;
    a.seq = 0;
    tb_set_shot_config_encode(&a, buf, sizeof buf, &len);
    TEST_ASSERT_EQUAL_HEX32(rk_crc32(buf, len), fwconfig_crc(&b));
}

static void test_bad_version_is_refused_and_nothing_changes(void)
{
    fwconfig_load(&cfg, &kv.kv);
    fwconfig_t before = cfg;
    tb_set_shot_config_t m = left_handed();
    m.config_version = 2;
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_BAD_VERSION, fwconfig_apply(&cfg, &m, &kv.kv));
    TEST_ASSERT_EQUAL_MEMORY(&before, &cfg, sizeof cfg);
    TEST_ASSERT_EQUAL_INT(FWCONFIG_DEFAULTS_NONE, fwconfig_load(&cfg, &kv.kv)); /* nothing stored */
}

static void test_out_of_range_values_are_refused(void)
{
    fwconfig_load(&cfg, &kv.kv);
    tb_set_shot_config_t m = left_handed();
    m.sensor_to_racket[8] = (int16_t)-m.sensor_to_racket[8]; /* flips det to -1: the silent-sign-flip bug */
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OUT_OF_RANGE, fwconfig_apply(&cfg, &m, &kv.kv));
    m = left_handed();
    tb_set_shot_config_sweet_spot_distance_set_si(&m, 0.9f); /* beyond the racket's length */
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_OUT_OF_RANGE, fwconfig_apply(&cfg, &m, &kv.kv));
}

static void test_corrupt_store_falls_back_to_defaults_and_says_so(void)
{
    fwconfig_load(&cfg, &kv.kv);
    tb_set_shot_config_t m = left_handed();
    fwconfig_apply(&cfg, &m, &kv.kv);
    kv.e[0].data[10] ^= 0x01; /* one flipped bit in NVS */
    fwconfig_t after;
    TEST_ASSERT_EQUAL_INT(FWCONFIG_DEFAULTS_CORRUPT, fwconfig_load(&after, &kv.kv));
    TEST_ASSERT_EQUAL_INT(TB_HANDEDNESS_RIGHT, after.msg.handedness);
    kv.e[0].len = 3; /* truncated */
    TEST_ASSERT_EQUAL_INT(FWCONFIG_DEFAULTS_CORRUPT, fwconfig_load(&after, &kv.kv));
}

static void test_storage_failure_reports_and_keeps_the_old_config(void)
{
    fwconfig_load(&cfg, &kv.kv);
    uint32_t crc = cfg.crc;
    kv.fail_writes = 1;
    tb_set_shot_config_t m = left_handed();
    TEST_ASSERT_EQUAL_INT(TB_COMMAND_RESULT_STORAGE_ERROR, fwconfig_apply(&cfg, &m, &kv.kv));
    TEST_ASSERT_EQUAL_HEX32(crc, cfg.crc);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_defaults_come_from_core_config);
    RUN_TEST(test_apply_persists_and_survives_reboot);
    RUN_TEST(test_crc_ignores_the_command_seq);
    RUN_TEST(test_bad_version_is_refused_and_nothing_changes);
    RUN_TEST(test_out_of_range_values_are_refused);
    RUN_TEST(test_corrupt_store_falls_back_to_defaults_and_says_so);
    RUN_TEST(test_storage_failure_reports_and_keeps_the_old_config);
    return UNITY_END();
}
