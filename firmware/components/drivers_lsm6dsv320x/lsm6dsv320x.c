#include "lsm6dsv320x.h"

#include <string.h>

#include "rk/config.h"

#define CTRL3_BDU 0x40u
#define CTRL3_IF_INC 0x04u
#define CTRL3_SW_RESET 0x01u
#define CTRL6_MUST_BE_1 0x08u
#define OP_MODE_HAODR (1u << 4) /* OP_MODE_[2:0] = 001: high-accuracy ODR mode */
#define XL_HG_REGOUT_EN 0x80u
#define FIFO_XL_HG_BATCH_EN 0x08u
#define FIFO_MODE_CONTINUOUS 0x06u
#define FIFO_STATUS2_OVR_LATCHED 0x08u
#define FIFO_STATUS2_DIFF8 0x01u

static int wr(lsm_t *imu, uint8_t reg, uint8_t v)
{
    return imu->bus.write(imu->bus.ctx, reg, &v, 1);
}

static int rd(lsm_t *imu, uint8_t reg, uint8_t *v)
{
    return imu->bus.read(imu->bus.ctx, reg, v, 1);
}

static lsm_status_t verify(lsm_t *imu, const lsm_reg_value_t *list, size_t n)
{
    for (size_t i = 0; i < n; i++) {
        uint8_t v;
        if (rd(imu, list[i].reg, &v) != 0) return LSM_ERR_BUS;
        if (v != list[i].value) {
            imu->mismatch_reg = list[i].reg;
            return LSM_ERR_READBACK;
        }
    }
    return LSM_OK;
}

lsm_status_t lsm_init(lsm_t *imu, const imu_bus_t *bus)
{
    const uint32_t reinit = imu->reinit_count;
    memset(imu, 0, sizeof *imu);
    imu->bus = *bus;
    imu->reinit_count = reinit;

    uint8_t id;
    if (rd(imu, LSM_REG_WHO_AM_I, &id) != 0) return LSM_ERR_BUS;
    if (id != LSM_WHO_AM_I_VALUE) return LSM_ERR_WHOAMI;

    /* software reset: every register back to default, sensor powered down */
    if (wr(imu, LSM_REG_CTRL3, CTRL3_BDU | CTRL3_IF_INC | CTRL3_SW_RESET) != 0) return LSM_ERR_BUS;
    uint8_t c3 = CTRL3_SW_RESET;
    for (int i = 0; i < 20 && (c3 & CTRL3_SW_RESET); i++) {
        imu->bus.delay_ms(imu->bus.ctx, 1);
        if (rd(imu, LSM_REG_CTRL3, &c3) != 0) return LSM_ERR_BUS;
    }
    if (c3 & CTRL3_SW_RESET) return LSM_ERR_RESET;

    if (rk_scales_from_codes(RK_ACCEL_FS_CODE, RK_GYRO_FS_CODE, RK_HIGHG_FS_CODE, &imu->scales) != RK_OK) {
        return LSM_ERR_RANGE;
    }

    /* 1. while powered down: interface, HAODR set, full scales (datasheet: FS and HAODR only in power-down) */
    const lsm_reg_value_t powered_down[] = {
        { LSM_REG_CTRL3, CTRL3_BDU | CTRL3_IF_INC },
        { LSM_REG_HAODR_CFG, RK_IMU_HAODR_SEL },
        { LSM_REG_CTRL6, CTRL6_MUST_BE_1 | RK_GYRO_FS_CODE },
        { LSM_REG_CTRL8, RK_ACCEL_FS_CODE },
    };
    for (size_t i = 0; i < sizeof powered_down / sizeof powered_down[0]; i++) {
        if (wr(imu, powered_down[i].reg, powered_down[i].value) != 0) return LSM_ERR_BUS;
    }
    lsm_status_t st = verify(imu, powered_down, sizeof powered_down / sizeof powered_down[0]);
    if (st != LSM_OK) return st; /* e.g. a gyro range code the chip does not hold: never stream with a wrong scale */

    /* 2. start: high-accuracy ODR mode at 1000 Hz, high-g channel on */
    const lsm_reg_value_t running[] = {
        { LSM_REG_CTRL1, OP_MODE_HAODR | RK_IMU_ODR_CODE },
        { LSM_REG_CTRL2, OP_MODE_HAODR | RK_IMU_ODR_CODE },
        { LSM_REG_CTRL1_XL_HG, XL_HG_REGOUT_EN | (RK_IMU_HIGHG_ODR_CODE << 3) | RK_HIGHG_FS_CODE },
    };
    for (size_t i = 0; i < sizeof running / sizeof running[0]; i++) {
        if (wr(imu, running[i].reg, running[i].value) != 0) return LSM_ERR_BUS;
    }
    st = verify(imu, running, sizeof running / sizeof running[0]);
    if (st != LSM_OK) return st;

    /* 3. FIFO (FW-8): gyro and low-g batched at the ODR code (HAODR: 1000 Hz), high-g at its ODR, continuous */
    const lsm_reg_value_t fifo[] = {
        { LSM_REG_FIFO_CTRL3, (uint8_t)((RK_IMU_ODR_CODE << 4) | RK_IMU_ODR_CODE) },
        { LSM_REG_COUNTER_BDR1, FIFO_XL_HG_BATCH_EN },
        { LSM_REG_FIFO_CTRL4, FIFO_MODE_CONTINUOUS },
    };
    for (size_t i = 0; i < sizeof fifo / sizeof fifo[0]; i++) {
        if (wr(imu, fifo[i].reg, fifo[i].value) != 0) return LSM_ERR_BUS;
    }
    st = verify(imu, fifo, sizeof fifo / sizeof fifo[0]);
    if (st != LSM_OK) return st;

    /* the full configuration, as one list for lsm_check_config (CTRL3 omitted: SW_RESET/BOOT self-clear) */
    imu->expected[0] = powered_down[1];
    imu->expected[1] = powered_down[2];
    imu->expected[2] = powered_down[3];
    imu->expected[3] = running[0];
    imu->expected[4] = running[1];
    imu->expected[5] = running[2];
    imu->expected[6] = fifo[0];
    imu->expected[7] = fifo[1];
    imu->expected[8] = fifo[2];
    imu->bus.delay_ms(imu->bus.ctx, 10); /* first samples after start-up */
    imu->streaming = true;
    return LSM_OK;
}

static int16_t le16(const uint8_t *p)
{
    return (int16_t)(uint16_t)((uint16_t)p[0] | ((uint16_t)p[1] << 8));
}

lsm_status_t lsm_read_sample(lsm_t *imu, rk_sample_t *out)
{
    if (!imu->streaming) return LSM_ERR_READBACK;
    uint8_t g[6], a[6], h[6];
    if (imu->bus.read(imu->bus.ctx, LSM_REG_OUTX_L_G, g, 6) != 0 ||
        imu->bus.read(imu->bus.ctx, LSM_REG_OUTX_L_A, a, 6) != 0 ||
        imu->bus.read(imu->bus.ctx, LSM_REG_OUT_HG, h, 6) != 0) {
        return LSM_ERR_BUS;
    }
    const int16_t raw[9] = { le16(a), le16(a + 2), le16(a + 4), le16(g), le16(g + 2), le16(g + 4),
                             le16(h), le16(h + 2), le16(h + 4) };
    rk_sample_from_raw(raw, &imu->scales, out); /* FW-4: the one place counts become SI */
    return LSM_OK;
}

lsm_status_t lsm_fifo_read(lsm_t *imu, lsm_fifo_word_t *words, size_t max, size_t *n, size_t *level, bool *overrun)
{
    *n = 0;
    *level = 0;
    *overrun = false;
    if (!imu->streaming) return LSM_ERR_READBACK;
    uint8_t st[2];
    if (imu->bus.read(imu->bus.ctx, LSM_REG_FIFO_STATUS1, st, 2) != 0) return LSM_ERR_BUS;
    *overrun = (st[1] & FIFO_STATUS2_OVR_LATCHED) != 0;
    size_t avail = (size_t)st[0] | ((size_t)(st[1] & FIFO_STATUS2_DIFF8) << 8);
    size_t take = avail < max ? avail : max;
    *level = avail;
    if (take == 0) return LSM_OK;
    _Static_assert(sizeof(lsm_fifo_word_t) == LSM_FIFO_WORD_BYTES, "FIFO word is tag + 6 bytes, unpadded");
    if (imu->bus.read(imu->bus.ctx, LSM_REG_FIFO_TAG, (uint8_t *)words, take * LSM_FIFO_WORD_BYTES) != 0) {
        return LSM_ERR_BUS;
    }
    *n = take;
    return LSM_OK;
}

lsm_status_t lsm_check_config(lsm_t *imu)
{
    if (!imu->streaming) return LSM_ERR_READBACK;
    return verify(imu, imu->expected, LSM_CONFIG_REGS);
}

lsm_status_t lsm_bench_set_gyro_fs(lsm_t *imu, uint8_t code, uint8_t *readback)
{
    if (wr(imu, LSM_REG_CTRL2, 0) != 0) return LSM_ERR_BUS; /* gyro power-down: FS may only change here */
    imu->bus.delay_ms(imu->bus.ctx, 5);
    if (wr(imu, LSM_REG_CTRL6, (uint8_t)(CTRL6_MUST_BE_1 | (code & 0x07u))) != 0) return LSM_ERR_BUS;
    if (rd(imu, LSM_REG_CTRL6, readback) != 0) return LSM_ERR_BUS;
    if (wr(imu, LSM_REG_CTRL2, OP_MODE_HAODR | RK_IMU_ODR_CODE) != 0) return LSM_ERR_BUS;
    imu->bus.delay_ms(imu->bus.ctx, 80); /* gyro turn-on time */
    imu->streaming = false; /* the scale no longer matches imu->scales: normal reads are refused until re-init */
    return (*readback & 0x07u) == (code & 0x07u) ? LSM_OK : LSM_ERR_READBACK;
}

lsm_status_t lsm_bench_read_gyro_raw(lsm_t *imu, int16_t raw[3])
{
    uint8_t g[6];
    if (imu->bus.read(imu->bus.ctx, LSM_REG_OUTX_L_G, g, 6) != 0) return LSM_ERR_BUS;
    raw[0] = le16(g);
    raw[1] = le16(g + 2);
    raw[2] = le16(g + 4);
    return LSM_OK;
}

lsm_status_t lsm_recover_if_needed(lsm_t *imu)
{
    lsm_status_t st = lsm_check_config(imu);
    if (st != LSM_ERR_READBACK) return st;
    imu->streaming = false;
    imu->reinit_count++;
    const imu_bus_t bus = imu->bus;
    return lsm_init(imu, &bus);
}
