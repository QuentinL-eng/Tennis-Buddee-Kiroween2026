/* Shot analysis (requirement FW-10, firmware task 13): one impact window -> stroke, spin type, speeds, face angle,
 * path and impact location. Pure function of its inputs; no state, no heap.
 *
 * Ported once from the old project's ShotAnalyzer.swift as a behaviour spec (reference only, no code copied); every
 * tuning constant is in config.h with its provenance. What the numbers are worth (read before trusting one):
 *   - stroke type: rules fitted on one labelled indoor session (22 light hits), so that score is in-sample;
 *   - swing speed: gyro across the shaft times an ASSUMED 1.15 m radius that was never fitted;
 *   - ball speed and ball spin: ESTIMATES with no ground truth (the wall-speed test was never recorded); the old
 *     project's own note says the ball speed "still reads 2-3x high on light hits" (measured under a gyro that was
 *     itself 2x high, never re-measured);
 *   - impact location: ESTIMATES from the roll ratio, frame ringing and handle kick; never validated against a
 *     known hit position.
 * The protocol marks ball speed, ball spin and impact location as estimates; consumers must too.
 *
 * Inputs: the window as rk_window_extract builds it (SENSOR frame, SI, impact at RK_WINDOW_PRE_SAMPLES), the
 * sensor-to-racket frame, and the orientation at contact (racket frame -> gravity-aligned world, z up).
 * Holes in the window (zero-filled gaps) are tolerated in the pre/post rotation means and in the 350 ms turn
 * (interpolated like the old code did for gaps up to 60 ms). A hole in the samples the along-racket estimate needs
 * clears `along_valid` (and zeroes that estimate); no real samples at all just before or after contact is
 * RK_ERR_NO_DATA rather than a plausible-looking guess. */
#ifndef RK_SHOT_H
#define RK_SHOT_H

#include <stdbool.h>

#include "rk/frame.h"
#include "rk/orient.h"
#include "rk/status.h"
#include "rk/window.h"

typedef enum {
    RK_STROKE_FOREHAND = 0, /* values equal the protocol's StrokeType */
    RK_STROKE_BACKHAND = 1,
    RK_STROKE_SERVE = 2,
    RK_STROKE_VOLLEY = 3
} rk_stroke_t;

typedef enum {
    RK_SPIN_TOPSPIN = 0, /* values equal the protocol's SpinType */
    RK_SPIN_FLAT = 1,
    RK_SPIN_SLICE = 2
} rk_spin_t;

typedef struct {
    float effective_radius_m; /* swing radius: the config's swing_radius (RK_SWING_RADIUS_M until fitted) */
    bool right_handed;
    int forehand_sign;        /* +1 or -1: sign of the racket-frame rotation about y on this player's forehand;
                               * 0 = not taught, use the world-frame rule (the app can learn and send it later) */
} rk_shot_profile_t;

/* Defaults from config.h: RK_SWING_RADIUS_M, right-handed, sign not taught. */
void rk_shot_profile_default(rk_shot_profile_t *p);

typedef struct {
    rk_stroke_t stroke;
    rk_spin_t spin;
    float swing_speed_mps;     /* racket speed at the sweet spot before contact */
    float ball_speed_mps;      /* ESTIMATE, still-ball formula (1 + e) v */
    float ball_spin_rads;      /* ESTIMATE */
    float face_angle_rad;      /* tilt of the face that meets the ball; positive = open (tilted up) */
    float swing_path_rad;      /* racket path at contact; positive = low to high */
    float impact_along_m;      /* ESTIMATE, from the sweet spot, positive toward the tip; 0 unless along_valid */
    float impact_across_m;     /* ESTIMATE, from the sweet spot, across the face */
    /* the features behind the decisions, kept for tests and for recalibration */
    float swing_deg;           /* turn of the racket in the 350 ms before contact */
    float vertical_spin;       /* share of the rotation about world vertical, forehand way positive */
    float tip_up;              /* racket long axis dot world up at contact */
    float roll_ratio, ring_norm, jolt;
    bool along_valid;          /* false when a gap hid the samples the along-racket estimate needs; the ball speed
                                * estimate then assumes a centred hit */
} rk_shot_t;

/* Analyse the window around its impact sample (index RK_WINDOW_PRE_SAMPLES).
 *   RK_OK            result filled;
 *   RK_ERR_ARG       NULL pointer, or a radius that is not positive;
 *   RK_ERR_NO_DATA   no valid samples just before or just after contact;
 *   RK_ERR_DT        a non-finite value in the window. */
rk_status_t rk_shot_analyze(const rk_window_t *w, const rk_frame_t *frame, const rk_quat_t *q_contact,
                            const rk_shot_profile_t *profile, rk_shot_t *out);

#endif /* RK_SHOT_H */
