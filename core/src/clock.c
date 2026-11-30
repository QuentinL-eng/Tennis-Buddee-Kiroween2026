/* Racket-to-phone clock fit. See rk/clock.h. */
#include "rk/clock.h"

#include <math.h>
#include <stdbool.h>
#include <stddef.h>

#define EMPTY_BIN INT64_MIN
#define MIN_SIGMA_S 1e-6 /* an exact line has no spread: do not drop points for rounding noise */

typedef struct {
    double a, b;     /* y = a + b x, seconds relative to the first point */
    double var;      /* mean squared residual */
} line_t;

static double x_of(const rk_clock_point_t *p, const rk_clock_point_t *first)
{
    return (double)(uint32_t)(p->uptime_ms - first->uptime_ms) / 1000.0;
}

static double y_of(const rk_clock_point_t *p, const rk_clock_point_t *first)
{
    return (double)(p->host_ns - first->host_ns) / 1e9;
}

static int64_t round_i64(double v)
{
    return (int64_t)(v >= 0.0 ? v + 0.5 : v - 0.5);
}

/* least squares through k points; false if they all have the same x */
static bool fit_line(const rk_clock_point_t *p, uint32_t k, const rk_clock_point_t *first, line_t *out)
{
    double mx = 0.0, my = 0.0;
    for (uint32_t i = 0; i < k; i++) {
        mx += x_of(&p[i], first);
        my += y_of(&p[i], first);
    }
    mx /= (double)k;
    my /= (double)k;
    double sxx = 0.0, sxy = 0.0;
    for (uint32_t i = 0; i < k; i++) {
        const double dx = x_of(&p[i], first) - mx;
        sxx += dx * dx;
        sxy += dx * (y_of(&p[i], first) - my);
    }
    if (!(sxx > 0.0)) return false;
    out->b = sxy / sxx;
    out->a = my - out->b * mx;
    double ss = 0.0;
    for (uint32_t i = 0; i < k; i++) {
        const double r = y_of(&p[i], first) - (out->a + out->b * x_of(&p[i], first));
        ss += r * r;
    }
    out->var = ss / (double)k;
    return true;
}

/* the fastest packet of every bin, in time order, packed to the front of `scratch`; returns how many */
static uint32_t fastest_per_bin(const rk_clock_point_t *pts, uint32_t n, rk_clock_point_t *scratch, uint32_t cap,
                                double span_s)
{
    double width = (double)RK_CLOCK_BIN_S;
    if (span_s / (double)(cap - 1u) > width) width = span_s / (double)(cap - 1u); /* few bins available: widen */
    for (uint32_t i = 0; i < cap; i++) scratch[i].host_ns = EMPTY_BIN;
    for (uint32_t i = 0; i < n; i++) {
        uint32_t bin = (uint32_t)(x_of(&pts[i], &pts[0]) / width);
        if (bin >= cap) bin = cap - 1u;
        rk_clock_point_t *s = &scratch[bin];
        /* delay proxy: host - uptime; the smaller, the faster the packet */
        if (s->host_ns == EMPTY_BIN || y_of(&pts[i], &pts[0]) - x_of(&pts[i], &pts[0]) <
                                           y_of(s, &pts[0]) - x_of(s, &pts[0])) {
            *s = pts[i];
        }
    }
    uint32_t k = 0;
    for (uint32_t i = 0; i < cap; i++) {
        if (scratch[i].host_ns != EMPTY_BIN) scratch[k++] = scratch[i];
    }
    return k;
}

static rk_status_t fail(rk_clock_fit_t *out, rk_status_t why)
{
    *out = (rk_clock_fit_t){ 0 };
    out->status = RK_CLOCK_FAILED;
    return why;
}

rk_status_t rk_clock_fit(const rk_clock_point_t *pts, uint32_t n, rk_clock_point_t *scratch, uint32_t scratch_cap,
                         rk_clock_fit_t *out)
{
    if (out == NULL) return RK_ERR_ARG;
    if (pts == NULL || scratch == NULL || n < 2u || scratch_cap < (uint32_t)RK_CLOCK_MIN_POINTS) {
        return fail(out, RK_ERR_ARG);
    }
    for (uint32_t i = 1; i < n; i++) {
        if (pts[i].uptime_ms < pts[i - 1u].uptime_ms) return fail(out, RK_ERR_ARG); /* a reboot: fit each boot alone */
    }
    const double span_s = x_of(&pts[n - 1u], &pts[0]);
    if (span_s < (double)RK_CLOCK_MIN_SPAN_S) return fail(out, RK_ERR_NOT_READY);

    uint32_t k = fastest_per_bin(pts, n, scratch, scratch_cap, span_s);
    if (k < (uint32_t)RK_CLOCK_MIN_POINTS) return fail(out, RK_ERR_NOT_READY);

    line_t line;
    if (!fit_line(scratch, k, &pts[0], &line)) return fail(out, RK_ERR_NOT_READY);
    /* drop the fastest packets that still sit far from the line, then fit again */
    double limit2 = (double)RK_CLOCK_OUTLIER_SIGMA * (double)RK_CLOCK_OUTLIER_SIGMA * line.var;
    if (limit2 < MIN_SIGMA_S * MIN_SIGMA_S) limit2 = MIN_SIGMA_S * MIN_SIGMA_S;
    uint32_t kept = 0;
    for (uint32_t i = 0; i < k; i++) {
        const double r = y_of(&scratch[i], &pts[0]) - (line.a + line.b * x_of(&scratch[i], &pts[0]));
        if (r * r <= limit2) scratch[kept++] = scratch[i];
    }
    if (kept < (uint32_t)RK_CLOCK_MIN_POINTS || !fit_line(scratch, kept, &pts[0], &line)) {
        return fail(out, RK_ERR_NO_DATA);
    }

    const double rms = (double)sqrtf((float)line.var);
    if (rms > (double)RK_CLOCK_WEAK_RMS_S) return fail(out, RK_ERR_NO_DATA);
    out->ref_uptime_ms = pts[0].uptime_ms;
    out->ref_host_ns = pts[0].host_ns + round_i64(line.a * 1e9);
    out->rate = line.b;
    out->drift_ppm = (line.b - 1.0) * 1e6;
    out->points_used = kept;
    out->residual_rms_s = rms;
    out->status = rms <= (double)RK_CLOCK_OK_RMS_S ? RK_CLOCK_OK : RK_CLOCK_WEAK;
    return RK_OK;
}

int64_t rk_clock_host_ns(const rk_clock_fit_t *fit, uint32_t uptime_ms)
{
    const double d_ms = (double)((int64_t)uptime_ms - (int64_t)fit->ref_uptime_ms);
    return fit->ref_host_ns + round_i64(fit->rate * d_ms * 1e6);
}
