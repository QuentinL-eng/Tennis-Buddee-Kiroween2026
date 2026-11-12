/* Racket orientation filter (requirement C-5): a complementary filter on gyro + gravity (ADR 0005).
 * Inputs are in the RACKET frame (apply rk_frame first) and SI units. The quaternion q maps racket-frame
 * vectors to a gravity-aligned world frame (world +z up, yaw free): v_world = q * v_racket * conj(q). */
#ifndef RK_ORIENT_H
#define RK_ORIENT_H

#include <stdbool.h>

#include "rk/status.h"

typedef struct {
    float w, x, y, z;
} rk_quat_t;

typedef struct {
    rk_quat_t q;
    bool started; /* false until the first valid update; then q starts from gravity with yaw 0 */
} rk_orient_t;

void rk_orient_init(rk_orient_t *o);

/* One step. accel in m/s2 (low-g), gyro in rad/s, dt_s = time since the previous sample, taken from sample
 * timestamps by the caller (never assumed). Returns:
 *   RK_OK          integrated normally;
 *   RK_ERR_DT      dt_s <= 0 or not finite: state unchanged;
 *   RK_ORIENT_RESTARTED  first sample or dt_s > RK_ORIENT_MAX_DT_S (a gap): restarted from gravity;
 *   RK_ERR_ARG     non-finite input: state unchanged. */
rk_status_t rk_orient_update(rk_orient_t *o, const float accel[3], const float gyro[3], float dt_s);

/* World "up" expressed in the racket frame (unit vector). */
void rk_orient_up(const rk_orient_t *o, float up[3]);

#endif /* RK_ORIENT_H */
