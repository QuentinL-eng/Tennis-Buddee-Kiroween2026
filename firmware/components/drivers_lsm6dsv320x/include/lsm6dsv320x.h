/* LSM6DSV320X driver (FW-1..FW-5). Register values from DS14623 Rev 3.
 * - All range and ODR writes happen with the sensor powered down (the datasheet requires it; the old firmware's
 *   running range change never took effect).
 * - Every configuration register is read back; any mismatch refuses streaming (LSM_ERR_READBACK).
 * - Raw counts become SI in exactly one place: rk_sample_from_raw() with the scales of the codes read back.
 * Register access goes through imu_bus_t, so the logic runs on the host against a fake register file. */
#ifndef LSM6DSV320X_H
#define LSM6DSV320X_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "rk/units.h"

#define LSM_WHO_AM_I_VALUE 0x73u

/* Registers used (DS14623 Table 26) */
#define LSM_REG_WHO_AM_I 0x0Fu
#define LSM_REG_CTRL1 0x10u        /* accel: OP_MODE_XL[6:4], ODR_XL[3:0] */
#define LSM_REG_CTRL2 0x11u        /* gyro: OP_MODE_G[6:4], ODR_G[3:0] */
#define LSM_REG_CTRL3 0x12u        /* BOOT, BDU, IF_INC, SW_RESET */
#define LSM_REG_CTRL6 0x15u        /* bit 3 must be 1, FS_G[2:0] */
#define LSM_REG_CTRL8 0x17u        /* FS_XL[1:0] */
#define LSM_REG_OUTX_L_G 0x22u     /* 6 bytes gyro */
#define LSM_REG_OUTX_L_A 0x28u     /* 6 bytes low-g accel */
#define LSM_REG_OUT_HG 0x34u       /* 6 bytes high-g accel (UI_OUTX_L_A_OIS_HG) */
#define LSM_REG_CTRL1_XL_HG 0x4Eu  /* XL_HG_REGOUT_EN[7], ODR_XL_HG[5:3], FS_XL_HG[2:0] */
#define LSM_REG_HAODR_CFG 0x62u    /* HAODR_SEL[1:0] */
#define LSM_REG_FIFO_CTRL3 0x09u   /* BDR_GY[7:4], BDR_XL[3:0] */
#define LSM_REG_FIFO_CTRL4 0x0Au   /* FIFO_MODE[2:0]; 110 = continuous */
#define LSM_REG_COUNTER_BDR1 0x0Bu /* XL_HG_BATCH_EN[3] */
#define LSM_REG_FIFO_STATUS1 0x1Bu /* DIFF_FIFO[7:0]; STATUS2 0x1C: OVR_LATCHED[3], DIFF_FIFO_8[0] */
#define LSM_REG_FIFO_TAG 0x78u     /* TAG_SENSOR[7:3], TAG_CNT[2:1]; then 6 data bytes 0x79..0x7E */

/* FIFO tags (DS14623 Table 232) */
#define LSM_TAG_GYRO 0x01u
#define LSM_TAG_ACCEL 0x02u
#define LSM_TAG_HIGHG 0x1Du
#define LSM_FIFO_WORD_BYTES 7u
#define LSM_FIFO_MAX_WORDS 511u    /* DIFF_FIFO is 9 bits */

typedef struct {
    uint8_t tag; /* raw tag byte: sensor = tag >> 3, time slot = (tag >> 1) & 3 */
    uint8_t d[6];
} lsm_fifo_word_t;

typedef struct {
    int (*write)(void *ctx, uint8_t reg, const uint8_t *data, size_t n); /* 0 = ok */
    int (*read)(void *ctx, uint8_t reg, uint8_t *data, size_t n);        /* 0 = ok */
    void (*delay_ms)(void *ctx, uint32_t ms);
    void *ctx;
} imu_bus_t;

typedef enum {
    LSM_OK = 0,
    LSM_ERR_BUS = -1,       /* I2C failed */
    LSM_ERR_WHOAMI = -2,    /* wrong or no chip */
    LSM_ERR_READBACK = -3,  /* a configuration register did not hold the written value: streaming refused */
    LSM_ERR_RANGE = -4,     /* rk_units refused the full-scale codes (ADR 0004) */
    LSM_ERR_RESET = -5      /* software reset did not complete */
} lsm_status_t;

typedef struct {
    uint8_t reg;
    uint8_t value;
} lsm_reg_value_t;

#define LSM_CONFIG_REGS 9

typedef struct {
    imu_bus_t bus;
    rk_scales_t scales;
    lsm_reg_value_t expected[LSM_CONFIG_REGS]; /* the configuration as written, compared on every check */
    bool streaming;
    uint32_t reinit_count;
    uint8_t mismatch_reg;                      /* first register that failed readback (diag) */
} lsm_t;

/* Identify, reset, configure in power-down, read back, start at 1000 Hz. */
lsm_status_t lsm_init(lsm_t *imu, const imu_bus_t *bus);

/* FW-8: read up to `max` FIFO words (gyro, low-g and high-g are batched at the ODR, continuous mode).
 * *n = words read (the oldest ones); *level = words the FIFO held before this read (>= *n; the rest stay for the
 * next call); *overrun = the FIFO overwrote unread words since the last call (FIFO_OVR_LATCHED, cleared by this
 * read). One burst from FIFO_DATA_OUT_TAG: assumes the address wraps 0x7E -> 0x78 (bench check: every
 * word's tag is a batched sensor). */
lsm_status_t lsm_fifo_read(lsm_t *imu, lsm_fifo_word_t *words, size_t max, size_t *n, size_t *level, bool *overrun);

/* One sample (gyro, low-g, high-g) from the output registers, converted to SI with the read-back scales.
 * Diag and bench only: streaming goes through the FIFO. */
lsm_status_t lsm_read_sample(lsm_t *imu, rk_sample_t *out);

/* FW-5: compare the live configuration with what was written. LSM_ERR_READBACK means the IMU lost its settings. */
lsm_status_t lsm_check_config(lsm_t *imu);

/* FW-5: run lsm_check_config and, if the settings were lost, re-initialise and count it. */
lsm_status_t lsm_recover_if_needed(lsm_t *imu);

/* Bench only (diag "gyro sweep", ADR 0004): power the gyro down, write FS_G = code, read it back, restart.
 * Writes the read-back CTRL6 to *readback. Does not change imu->scales: streaming code never sees an
 * unverified range. Returns LSM_ERR_READBACK if the chip did not hold the code. */
lsm_status_t lsm_bench_set_gyro_fs(lsm_t *imu, uint8_t code, uint8_t *readback);

/* Bench only: raw gyro counts (x, y, z) without conversion. */
lsm_status_t lsm_bench_read_gyro_raw(lsm_t *imu, int16_t raw[3]);

#endif /* LSM6DSV320X_H */
