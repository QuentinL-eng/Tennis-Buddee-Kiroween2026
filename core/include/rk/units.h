/* Raw sensor counts -> SI units (requirement C-4). The firmware IMU driver is the only caller on the racket;
 * after this point every value is in m/s2 or rad/s (principle 3). */
#ifndef RK_UNITS_H
#define RK_UNITS_H

#include <stdint.h>

#include "rk/status.h"

/* One IMU sample in SI units, sensor frame. */
typedef struct {
    float ax, ay, az; /* m/s2, low-g accelerometer */
    float gx, gy, gz; /* rad/s */
    float hx, hy, hz; /* m/s2, high-g accelerometer */
} rk_sample_t;

/* SI units per raw count for each channel group. These are also the protocol window scales. */
typedef struct {
    float accel_mps2_per_count;
    float gyro_rads_per_count;
    float highg_mps2_per_count;
} rk_scales_t;

/* Look up scales from the register full-scale codes (FS_XL, FS_G, FS_XL_HG).
 * Returns RK_ERR_RANGE_CODE for any code core does not accept (see config.h and ADR 0004). */
rk_status_t rk_scales_from_codes(uint8_t fs_xl, uint8_t fs_g, uint8_t fs_hg, rk_scales_t *out);

/* raw = { ax, ay, az, gx, gy, gz, hx, hy, hz } in counts. */
void rk_sample_from_raw(const int16_t raw[9], const rk_scales_t *scales, rk_sample_t *out);

#endif /* RK_UNITS_H */
