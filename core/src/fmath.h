/* Deterministic float maths for core (private header; ADR 0006).
 * libm transcendental functions differ between platforms and even between -O levels (clang merges sinf+cosf
 * into __sincosf_stret at -O2), so core never calls them. These use only IEEE + and * (no FMA: -ffp-contract=off),
 * which are bit-identical on every IEEE-754 float32 target, including soft-float on the ESP32-C3. */
#ifndef RK_FMATH_H
#define RK_FMATH_H

/* sin and cos of x for any finite x. Absolute error < 2e-7 for |x| <= pi; larger x is range-reduced first. */
void rk_sincosf(float x, float *s, float *c);

/* asin of x, with x clamped to [-1, 1] (a unit-vector component can land a rounding error outside it).
 * Absolute error < 3e-7. Only + * and sqrtf, so bit-identical on every IEEE-754 float32 target. */
float rk_asinf(float x);

#endif /* RK_FMATH_H */
