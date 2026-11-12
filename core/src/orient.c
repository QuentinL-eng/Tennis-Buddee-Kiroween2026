#include "rk/orient.h"

#include <math.h>
#include <stddef.h>

#include "fmath.h"
#include "rk/config.h"

static rk_quat_t qmul(rk_quat_t a, rk_quat_t b)
{
    rk_quat_t r = {
        a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
        a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
    };
    return r;
}

static rk_quat_t qnorm(rk_quat_t q)
{
    float n = sqrtf(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z);
    rk_quat_t r = { q.w / n, q.x / n, q.y / n, q.z / n };
    if (r.w < 0.0f) { /* keep w >= 0 so the same attitude always has the same representation */
        r.w = -r.w; r.x = -r.x; r.y = -r.y; r.z = -r.z;
    }
    return r;
}

/* Exact body-rate step q <- q * exp(w dt / 2): stays accurate at 40 rad/s, where first order would not. */
static rk_quat_t rotate(rk_quat_t q, const float w[3], float dt)
{
    float rate = sqrtf(w[0] * w[0] + w[1] * w[1] + w[2] * w[2]);
    if (!(rate > 0.0f)) {
        return q;
    }
    float half = 0.5f * rate * dt;
    float sin_h, cos_h;
    rk_sincosf(half, &sin_h, &cos_h); /* not libm: ADR 0006 */
    float s = sin_h / rate;
    rk_quat_t dq = { cos_h, w[0] * s, w[1] * s, w[2] * s };
    return qnorm(qmul(q, dq));
}

static bool finite3(const float v[3])
{
    return isfinite(v[0]) && isfinite(v[1]) && isfinite(v[2]);
}

/* Tilt-only attitude from measured gravity reaction a (yaw = 0): the rotation taking a_hat to world +z. */
static rk_quat_t from_gravity(const float a[3])
{
    float n = sqrtf(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
    if (!(n > 0.0f)) {
        rk_quat_t id = { 1, 0, 0, 0 };
        return id;
    }
    float ux = a[0] / n, uy = a[1] / n, uz = a[2] / n;
    /* shortest rotation from u to (0,0,1): axis u x z = (uy, -ux, 0), q = (1 + uz, uy, -ux, 0) normalised */
    if (uz < -0.999999f) { /* upside down: any horizontal axis; use x */
        rk_quat_t flip = { 0, 1, 0, 0 };
        return flip;
    }
    rk_quat_t q = { 1.0f + uz, uy, -ux, 0.0f };
    return qnorm(q);
}

void rk_orient_init(rk_orient_t *o)
{
    o->q.w = 1; o->q.x = 0; o->q.y = 0; o->q.z = 0;
    o->started = false;
}

void rk_orient_up(const rk_orient_t *o, float up[3])
{
    /* up_racket = conj(q) * (0,0,1) * q = third row of the rotation matrix of q */
    const rk_quat_t q = o->q;
    up[0] = 2.0f * (q.x * q.z - q.w * q.y);
    up[1] = 2.0f * (q.y * q.z + q.w * q.x);
    up[2] = q.w * q.w - q.x * q.x - q.y * q.y + q.z * q.z;
}

rk_status_t rk_orient_update(rk_orient_t *o, const float accel[3], const float gyro[3], float dt_s)
{
    if (o == NULL || accel == NULL || gyro == NULL || !finite3(accel) || !finite3(gyro)) {
        return RK_ERR_ARG;
    }
    if (!isfinite(dt_s) || !(dt_s > 0.0f)) {
        return RK_ERR_DT;
    }
    if (!o->started || dt_s > RK_ORIENT_MAX_DT_S) {
        o->q = from_gravity(accel);
        o->started = true;
        return RK_ORIENT_RESTARTED;
    }

    /* 1. predict: integrate the gyro to the time of this sample */
    o->q = rotate(o->q, gyro, dt_s);

    /* 2. correct: compare gravity measured NOW with up predicted for NOW. (Correcting before predicting
     * compares against the previous sample's attitude; at 40 rad/s that one-sample lag is 0.04 rad and
     * biases the rate by Kp * 0.04 rad/s.) */
    float an = sqrtf(accel[0] * accel[0] + accel[1] * accel[1] + accel[2] * accel[2]);
    if (fabsf(an - RK_STANDARD_GRAVITY) <= RK_ORIENT_ACCEL_GATE_MPS2) {
        float up[3];
        rk_orient_up(o, up);
        float ax = accel[0] / an, ay = accel[1] / an, az = accel[2] / an;
        /* error = measured up x predicted up; rotating by Kp * error turns the estimate toward gravity */
        const float e[3] = {
            RK_ORIENT_KP * (ay * up[2] - az * up[1]),
            RK_ORIENT_KP * (az * up[0] - ax * up[2]),
            RK_ORIENT_KP * (ax * up[1] - ay * up[0]),
        };
        o->q = rotate(o->q, e, dt_s);
    }
    return RK_OK;
}
