/* Sensor-to-racket rotation (requirement C-6). The matrix is calibration data, stored with every recording;
 * it is never edited in code. Racket frame: x to the tip, y across the face, z face normal. */
#ifndef RK_FRAME_H
#define RK_FRAME_H

#include "rk/status.h"
#include "rk/units.h"

/* Row-major 3x3 rotation: v_racket = m * v_sensor. Only rk_frame_init() may fill it. */
typedef struct {
    float m[9];
} rk_frame_t;

/* Validate and store a rotation. Returns RK_ERR_NOT_ROTATION unless R*R^T = I and det(R) = +1 within
 * RK_ROTATION_TOLERANCE (a reflection, scale or skew is refused). */
rk_status_t rk_frame_init(rk_frame_t *out, const float m[9]);

/* v_racket = R * v_sensor. `in` and `out` may alias. */
void rk_frame_apply(const rk_frame_t *r, const float in[3], float out[3]);

/* Rotate all three vectors of a sample (accel, gyro, high-g) into the racket frame. May alias. */
void rk_frame_sample(const rk_frame_t *r, const rk_sample_t *in, rk_sample_t *out);

#endif /* RK_FRAME_H */
