/* Firmware task 9/10: LSM6DSV320X driver against a fake register file (FW-1..FW-5).
 * The fake models the datasheet rules the old firmware broke: full-scale and HAODR writes are ignored while the
 * sensor runs, and a register can be made to ignore writes (a chip that does not hold a value). */
#include "unity.h"

#include <string.h>

#include "lsm6dsv320x.h"
#include "rk/config.h"

typedef struct {
    uint8_t reg[256];
    int ignore_writes_to;   /* register that silently keeps its old value, or -1 */
    int fail_bus;
    int fs_writes_while_running;
    uint8_t whoami;
    uint8_t fifo[600 * 7]; /* queued FIFO words, tag + 6 bytes each */
    size_t fifo_words, fifo_head;
    bool fifo_ovr;         /* FIFO_OVR_LATCHED, cleared when FIFO_STATUS2 is read */
} fake_imu_t;

static fake_imu_t fk;

static void fake_reset_regs(void)
{
    memset(fk.reg, 0, sizeof fk.reg);
    fk.reg[LSM_REG_WHO_AM_I] = fk.whoami;
    fk.reg[LSM_REG_CTRL3] = 0x44; /* BDU | IF_INC (datasheet default) */
    fk.reg[LSM_REG_CTRL6] = 0x08;
}

static bool running(void)
{
    return (fk.reg[LSM_REG_CTRL1] & 0x0F) || (fk.reg[LSM_REG_CTRL2] & 0x0F);
}

static int f_write(void *ctx, uint8_t reg, const uint8_t *d, size_t n)
{
    (void)ctx;
    if (fk.fail_bus) return -1;
    for (size_t i = 0; i < n; i++, reg++) {
        if (reg == fk.ignore_writes_to) continue;
        if (reg == LSM_REG_CTRL3 && (d[i] & 0x01)) { /* SW_RESET */
            fake_reset_regs();
            continue;
        }
        if ((reg == LSM_REG_CTRL6 || reg == LSM_REG_CTRL8 || reg == LSM_REG_HAODR_CFG) && running()) {
            fk.fs_writes_while_running++; /* the datasheet says this does not take effect */
            continue;
        }
        if (reg == LSM_REG_WHO_AM_I) continue;
        fk.reg[reg] = d[i];
    }
    return 0;
}

static int f_read(void *ctx, uint8_t reg, uint8_t *d, size_t n)
{
    (void)ctx;
    if (fk.fail_bus) return -1;
    if (reg == LSM_REG_FIFO_STATUS1 && n == 2) {
        size_t left = fk.fifo_words - fk.fifo_head;
        d[0] = (uint8_t)(left & 0xFFu);
        d[1] = (uint8_t)(((left >> 8) & 1u) | (fk.fifo_ovr ? 0x08u : 0u));
        fk.fifo_ovr = false;
        return 0;
    }
    if (reg == LSM_REG_FIFO_TAG) { /* burst: the address wraps 0x7E -> 0x78, one word per 7 bytes */
        if (n % 7 != 0 || n / 7 > fk.fifo_words - fk.fifo_head) return -1;
        memcpy(d, &fk.fifo[fk.fifo_head * 7], n);
        fk.fifo_head += n / 7;
        return 0;
    }
    for (size_t i = 0; i < n; i++) d[i] = fk.reg[(uint8_t)(reg + i)];
    return 0;
}

static void fifo_push(uint8_t tag, uint8_t fill)
{
    uint8_t *p = &fk.fifo[fk.fifo_words++ * 7];
    p[0] = tag;
    memset(p + 1, fill, 6);
}

static void f_delay(void *ctx, uint32_t ms) { (void)ctx; (void)ms; }

static const imu_bus_t BUS = { f_write, f_read, f_delay, NULL };
static lsm_t imu;

void setUp(void)
{
    memset(&fk, 0, sizeof fk);
    fk.whoami = LSM_WHO_AM_I_VALUE;
    fk.ignore_writes_to = -1;
    fake_reset_regs();
    memset(&imu, 0, sizeof imu);
}
void tearDown(void) {}

static void test_init_configures_1khz_ranges_in_power_down_and_reads_back(void)
{
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_init(&imu, &BUS));
    TEST_ASSERT_TRUE(imu.streaming);
    TEST_ASSERT_EQUAL_INT(0, fk.fs_writes_while_running);   /* FW-2: ranges only while stopped */
    TEST_ASSERT_EQUAL_HEX8(0x0C, fk.reg[LSM_REG_CTRL6]);    /* FS_G = 100: +-2000 dps (FW-3) */
    TEST_ASSERT_EQUAL_HEX8(0x03, fk.reg[LSM_REG_CTRL8]);    /* FS_XL = 11: +-16 g */
    TEST_ASSERT_EQUAL_HEX8(0x01, fk.reg[LSM_REG_HAODR_CFG]);
    TEST_ASSERT_EQUAL_HEX8(0x19, fk.reg[LSM_REG_CTRL1]);    /* HAODR mode, ODR 1001 = 1000 Hz */
    TEST_ASSERT_EQUAL_HEX8(0x19, fk.reg[LSM_REG_CTRL2]);
    TEST_ASSERT_EQUAL_HEX8(0xA4, fk.reg[LSM_REG_CTRL1_XL_HG]); /* REGOUT_EN, 960 Hz, +-320 g */
    TEST_ASSERT_EQUAL_HEX8(0x99, fk.reg[LSM_REG_FIFO_CTRL3]);  /* gyro and low-g batched at code 1001 */
    TEST_ASSERT_EQUAL_HEX8(0x08, fk.reg[LSM_REG_COUNTER_BDR1]); /* high-g batched */
    TEST_ASSERT_EQUAL_HEX8(0x06, fk.reg[LSM_REG_FIFO_CTRL4]);  /* continuous mode */
}

static void test_fifo_config_is_part_of_the_checked_settings(void)
{
    fk.ignore_writes_to = LSM_REG_COUNTER_BDR1;
    TEST_ASSERT_EQUAL_INT(LSM_ERR_READBACK, lsm_init(&imu, &BUS));
    TEST_ASSERT_EQUAL_HEX8(LSM_REG_COUNTER_BDR1, imu.mismatch_reg);
    fk.ignore_writes_to = -1;
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_init(&imu, &BUS));
    fk.reg[LSM_REG_FIFO_CTRL4] = 0; /* FIFO switched to bypass behind our back */
    TEST_ASSERT_EQUAL_INT(LSM_ERR_READBACK, lsm_check_config(&imu));
}

static void test_fifo_read_takes_what_is_there_up_to_max(void)
{
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_init(&imu, &BUS));
    lsm_fifo_word_t w[8];
    size_t n = 99, level = 99;
    bool ovr = true;
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_fifo_read(&imu, w, 8, &n, &level, &ovr)); /* empty */
    TEST_ASSERT_EQUAL(0, n);
    TEST_ASSERT_EQUAL(0, level);
    TEST_ASSERT_FALSE(ovr);
    for (int i = 0; i < 12; i++) fifo_push((uint8_t)((LSM_TAG_GYRO << 3) | ((i & 3) << 1)), (uint8_t)i);
    fk.fifo_ovr = true;
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_fifo_read(&imu, w, 8, &n, &level, &ovr));
    TEST_ASSERT_EQUAL(8, n);
    TEST_ASSERT_EQUAL(12, level); /* what the FIFO held, not what fitted in the buffer (pbt-findings #1) */
    TEST_ASSERT_TRUE(ovr);
    TEST_ASSERT_EQUAL_HEX8((LSM_TAG_GYRO << 3) | (3 << 1), w[3].tag);
    TEST_ASSERT_EQUAL_HEX8(7, w[7].d[5]);
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_fifo_read(&imu, w, 8, &n, &level, &ovr));
    TEST_ASSERT_EQUAL(4, n);
    TEST_ASSERT_EQUAL(4, level);
    TEST_ASSERT_FALSE(ovr); /* latched flag cleared by the previous status read */
    TEST_ASSERT_EQUAL_HEX8(11, w[3].d[0]);
}

static void test_fifo_count_uses_the_ninth_bit(void)
{
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_init(&imu, &BUS));
    for (int i = 0; i < 300; i++) fifo_push(LSM_TAG_ACCEL << 3, 0);
    static lsm_fifo_word_t w[LSM_FIFO_MAX_WORDS];
    size_t n, level;
    bool ovr;
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_fifo_read(&imu, w, LSM_FIFO_MAX_WORDS, &n, &level, &ovr));
    TEST_ASSERT_EQUAL(300, n);
    TEST_ASSERT_EQUAL(300, level);
}

static void test_fifo_refused_when_not_streaming_or_bus_fails(void)
{
    lsm_fifo_word_t w[4];
    size_t n, level;
    bool ovr;
    TEST_ASSERT_EQUAL_INT(LSM_ERR_READBACK, lsm_fifo_read(&imu, w, 4, &n, &level, &ovr));
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_init(&imu, &BUS));
    fk.fail_bus = 1;
    TEST_ASSERT_EQUAL_INT(LSM_ERR_BUS, lsm_fifo_read(&imu, w, 4, &n, &level, &ovr));
    TEST_ASSERT_EQUAL(0, n);
}

static void test_wrong_chip_or_dead_bus(void)
{
    fk.whoami = 0x6B;
    fake_reset_regs();
    TEST_ASSERT_EQUAL_INT(LSM_ERR_WHOAMI, lsm_init(&imu, &BUS));
    fk.fail_bus = 1;
    TEST_ASSERT_EQUAL_INT(LSM_ERR_BUS, lsm_init(&imu, &BUS));
    TEST_ASSERT_FALSE(imu.streaming);
}

static void test_range_that_does_not_stick_refuses_streaming(void)
{
    fk.ignore_writes_to = LSM_REG_CTRL6; /* gyro full scale stays at the reset value */
    TEST_ASSERT_EQUAL_INT(LSM_ERR_READBACK, lsm_init(&imu, &BUS));
    TEST_ASSERT_EQUAL_HEX8(LSM_REG_CTRL6, imu.mismatch_reg);
    TEST_ASSERT_FALSE(imu.streaming);
    rk_sample_t s;
    TEST_ASSERT_EQUAL_INT(LSM_ERR_READBACK, lsm_read_sample(&imu, &s)); /* FW-1: no data with an unknown scale */
}

static void put16(uint8_t reg, int16_t v)
{
    fk.reg[reg] = (uint8_t)(uint16_t)v;
    fk.reg[reg + 1] = (uint8_t)((uint16_t)v >> 8);
}

static void test_sample_is_si_with_read_back_scales(void)
{
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_init(&imu, &BUS));
    put16(LSM_REG_OUTX_L_A + 4, 2049);  /* accel z: ~1 g at 0.488 mg/LSB */
    put16(LSM_REG_OUTX_L_G + 2, -1000); /* gyro y */
    put16(LSM_REG_OUT_HG + 0, 96);      /* high-g x: ~1 g at 10.417 mg/LSB */
    rk_sample_t s;
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_read_sample(&imu, &s));
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 9.80665f, s.az);
    TEST_ASSERT_FLOAT_WITHIN(1e-4f, -1000.0f * 70e-3f * 0.0174532925f, s.gy);
    TEST_ASSERT_FLOAT_WITHIN(0.02f, 9.80665f, s.hx);
    TEST_ASSERT_EQUAL_FLOAT(0.0f, s.ax);
    /* exactly what rk_sample_from_raw gives: the one conversion (FW-4) */
    const int16_t raw[9] = { 0, 0, 2049, 0, -1000, 0, 96, 0, 0 };
    rk_sample_t ref;
    rk_sample_from_raw(raw, &imu.scales, &ref);
    TEST_ASSERT_EQUAL_MEMORY(&ref, &s, sizeof s);
}

static void test_lost_settings_are_detected_and_recovered(void)
{
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_init(&imu, &BUS));
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_recover_if_needed(&imu));
    TEST_ASSERT_EQUAL_UINT32(0, imu.reinit_count);
    fake_reset_regs(); /* a brown-out reset the IMU but not the MCU */
    TEST_ASSERT_EQUAL_INT(LSM_ERR_READBACK, lsm_check_config(&imu));
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_recover_if_needed(&imu));
    TEST_ASSERT_EQUAL_UINT32(1, imu.reinit_count);
    TEST_ASSERT_EQUAL_HEX8(0x0C, fk.reg[LSM_REG_CTRL6]);
    TEST_ASSERT_EQUAL_INT(LSM_OK, lsm_check_config(&imu));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_init_configures_1khz_ranges_in_power_down_and_reads_back);
    RUN_TEST(test_wrong_chip_or_dead_bus);
    RUN_TEST(test_range_that_does_not_stick_refuses_streaming);
    RUN_TEST(test_sample_is_si_with_read_back_scales);
    RUN_TEST(test_lost_settings_are_detected_and_recovered);
    RUN_TEST(test_fifo_config_is_part_of_the_checked_settings);
    RUN_TEST(test_fifo_read_takes_what_is_there_up_to_max);
    RUN_TEST(test_fifo_count_uses_the_ninth_bit);
    RUN_TEST(test_fifo_refused_when_not_streaming_or_bus_fails);
    return UNITY_END();
}
