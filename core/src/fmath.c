#include "fmath.h"

#define RK_PI_F 3.14159265f
#define RK_HALF_PI_F 1.57079633f
#define RK_TWO_PI_F 6.28318531f

/* Taylor series on [-pi/2, pi/2], evaluated with Horner's rule: sin to x^11, cos to x^12.
 * Truncation error <= (pi/2)^13 / 13! ~ 5.7e-8 (sin) and (pi/2)^14 / 14! ~ 6.4e-9 (cos). */
static float sin_core(float x)
{
    const float x2 = x * x;
    float p = -2.5052108e-8f;             /* -1/11! */
    p = p * x2 + 2.7557319e-6f;           /*  1/9!  */
    p = p * x2 - 1.9841270e-4f;           /* -1/7!  */
    p = p * x2 + 8.3333333e-3f;           /*  1/5!  */
    p = p * x2 - 1.6666667e-1f;           /* -1/3!  */
    return x + x * x2 * p;
}

static float cos_core(float x)
{
    const float x2 = x * x;
    float p = 2.0876757e-9f;              /*  1/12! */
    p = p * x2 - 2.7557319e-7f;           /* -1/10! */
    p = p * x2 + 2.4801587e-5f;           /*  1/8!  */
    p = p * x2 - 1.3888889e-3f;           /* -1/6!  */
    p = p * x2 + 4.1666667e-2f;           /*  1/4!  */
    p = p * x2 - 0.5f;                    /* -1/2!  */
    return 1.0f + x2 * p;
}

void rk_sincosf(float x, float *s, float *c)
{
    /* reduce to [-pi, pi] (only reached for corrupt or huge inputs; normal steps are well below pi) */
    if (x > RK_PI_F || x < -RK_PI_F) {
        float k = (float)(int)(x / RK_TWO_PI_F + (x >= 0.0f ? 0.5f : -0.5f));
        x = x - k * RK_TWO_PI_F;
    }
    /* reflect [pi/2, pi] onto [0, pi/2]: sin(pi - x) = sin x, cos(pi - x) = -cos x */
    float sign_c = 1.0f;
    if (x > RK_HALF_PI_F) {
        x = RK_PI_F - x;
        sign_c = -1.0f;
    } else if (x < -RK_HALF_PI_F) {
        x = -RK_PI_F - x;
        sign_c = -1.0f;
    }
    *s = sin_core(x);
    *c = sign_c * cos_core(x);
}
