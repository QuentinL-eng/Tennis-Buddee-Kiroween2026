/* Racket-to-phone clock fit (capture spec CAP-17, CAP-21): racket uptime (ms, the clock Pose and TapEvent packets carry)
 * against the phone's monotonic clock (ns, taken when the packet arrived).
 *
 * Model: host = a + b * uptime + d. `b` is close to 1 (the racket's crystal drifts tens of ppm: 10 to 30 ms over ten
 * minutes, so it must be fitted), `d >= 0` is the delivery delay of that packet (connection interval, queueing). The fit
 * keeps the FASTEST packet of every RK_CLOCK_BIN_S seconds (smallest host - uptime, the packets with the least delay),
 * fits a line through those, drops the ones further than RK_CLOCK_OUTLIER_SIGMA from it, and fits again.
 *
 * What the fit cannot know: the delay of the fastest packets (about the shortest real BLE delivery time) is the same
 * for all of them and stays inside the offset. The per-shot refinement against the audio spike removes it (design).
 *
 * No heap: the caller gives a scratch array. Every time is a plain integer in, a double inside; the maths is sums and
 * one sqrtf, no libm transcendentals (ADR 0006), so C, Python and Swift give the same bits. */
#ifndef RK_CLOCK_H
#define RK_CLOCK_H

#include <stdint.h>

#include "rk/config.h"
#include "rk/status.h"

typedef struct {
    uint32_t uptime_ms; /* racket uptime of the packet (wraps after 49 days: fit each boot on its own) */
    int64_t host_ns;    /* phone monotonic time when it arrived */
} rk_clock_point_t;

typedef enum {
    RK_CLOCK_OK = 0,    /* residual RMS <= RK_CLOCK_OK_RMS_S */
    RK_CLOCK_WEAK = 1,  /* residual RMS <= RK_CLOCK_WEAK_RMS_S: usable, flagged */
    RK_CLOCK_FAILED = 2 /* no fit; the other fields are zero */
} rk_clock_status_t;

typedef struct {
    /* host_ns(u) = ref_host_ns + rate * (u - ref_uptime_ms) * 1e6, see rk_clock_host_ns */
    uint32_t ref_uptime_ms;
    int64_t ref_host_ns;
    double rate;           /* phone seconds per racket second */
    double drift_ppm;      /* (rate - 1) * 1e6 */
    uint32_t points_used;  /* fastest packets in the final line */
    double residual_rms_s; /* of those packets around the line */
    rk_clock_status_t status;
} rk_clock_fit_t;

/* Fit `n` points in arrival order (uptime must not go backwards; time must span RK_CLOCK_MIN_SPAN_S).
 * `scratch` holds one point per bin; `scratch_cap` of at least span / RK_CLOCK_BIN_S is best, with fewer the bins widen.
 *   RK_OK            fit filled, status ok or weak;
 *   RK_ERR_ARG       NULL pointer, n < 2, scratch_cap < RK_CLOCK_MIN_POINTS, or uptime went backwards;
 *   RK_ERR_NOT_READY too short (span below RK_CLOCK_MIN_SPAN_S) or fewer than RK_CLOCK_MIN_POINTS bins;
 *   RK_ERR_NO_DATA   too scattered: the residual RMS is above RK_CLOCK_WEAK_RMS_S (a clock that jumps, a link that
 *                    changed): no offset is better than a wrong one.
 * On any error `out` is zeroed with status RK_CLOCK_FAILED. */
rk_status_t rk_clock_fit(const rk_clock_point_t *pts, uint32_t n, rk_clock_point_t *scratch, uint32_t scratch_cap,
                         rk_clock_fit_t *out);

/* The phone time the fit assigns to racket uptime `uptime_ms` (any uptime, also before the first packet). */
int64_t rk_clock_host_ns(const rk_clock_fit_t *fit, uint32_t uptime_ms);

#endif /* RK_CLOCK_H */
