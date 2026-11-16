/* Shot analysis. See rk/shot.h for what each number is worth. Behaviour follows the old project's ShotAnalyzer.swift
 * (reference only); the code is written fresh for racket-frame SI windows. */
#include "rk/shot.h"

#include <math.h>
#include <stddef.h>

#include "fmath.h"
#include "rk/config.h"

#define N RK_WINDOW_SAMPLES
#define I0 RK_WINDOW_PRE_SAMPLES /* the impact sample */

/* Sample ranges the old analyser used, relative to the impact sample (all inside the 448-sample window). */
#define PRE_FIRST (I0 - 10)   /* rotation just before contact: samples [I0-10, I0-3] */
#define PRE_END (I0 - 2)
#define POST_FIRST (I0 + 12)  /* rotation just after contact, past the ~5 ms of contact itself: [I0+12, I0+29] */
#define POST_END (I0 + 30)
#define BASE_FIRST (I0 - 14)  /* handle-kick baseline: [I0-14, I0-5] */
#define BASE_END (I0 - 4)
#define KICK_FIRST (I0 - 1)   /* handle kick: [I0-1, I0+4] */
#define KICK_END (I0 + 5)
#define RING_FIRST I0         /* frame ringing: band-pass over [I0, I0+59], 4 samples of warm-up */
#define RING_END (I0 + 60)
#define MAX_GAP_SAMPLES 60    /* a hole counts for its real length up to 60 ms in the 350 ms turn */

_Static_assert(RING_END <= N && POST_END <= N, "the analysis ranges must fit the window");
_Static_assert(RK_SHOT_SWING_SPAN_SAMPLES <= I0, "the 350 ms turn must fit before the impact");

typedef struct {
    float x, y, z;
} v3;

static v3 make(float x, float y, float z)
{
    v3 v = { x, y, z };
    return v;
}
static v3 add(v3 a, v3 b) { return make(a.x + b.x, a.y + b.y, a.z + b.z); }
static v3 sub(v3 a, v3 b) { return make(a.x - b.x, a.y - b.y, a.z - b.z); }
static v3 scale(v3 a, float s) { return make(a.x * s, a.y * s, a.z * s); }
static float dot(v3 a, v3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static float len(v3 a) { return sqrtf(dot(a, a)); }
static v3 cross(v3 a, v3 b)
{
    return make(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

/* v' = q v conj(q) for a unit quaternion: v + 2 u x (u x v + w v), u = (x, y, z). */
static v3 rotate(const rk_quat_t *q, v3 v)
{
    const v3 u = make(q->x, q->y, q->z);
    return add(v, scale(cross(u, add(cross(u, v), scale(v, q->w))), 2.0f));
}

static bool is_finite(float x) { return x - x == 0.0f; }

/* A zero-filled gap (rk_window_extract) is all nine channels exactly zero; a real sample never is. */
static bool hole(const rk_sample_t *s)
{
    return s->ax == 0.0f && s->ay == 0.0f && s->az == 0.0f && s->gx == 0.0f && s->gy == 0.0f && s->gz == 0.0f &&
           s->hx == 0.0f && s->hy == 0.0f && s->hz == 0.0f;
}

/* Racket-frame vectors of window sample k. */
static v3 gyro_at(const rk_window_t *w, const rk_frame_t *f, int k)
{
    const float in[3] = { w->s[k].gx, w->s[k].gy, w->s[k].gz };
    float out[3];
    rk_frame_apply(f, in, out);
    return make(out[0], out[1], out[2]);
}

static v3 highg_at(const rk_window_t *w, const rk_frame_t *f, int k)
{
    const float in[3] = { w->s[k].hx, w->s[k].hy, w->s[k].hz };
    float out[3];
    rk_frame_apply(f, in, out);
    return make(out[0], out[1], out[2]);
}

/* Mean racket-frame gyro over [lo, hi), holes skipped. *count = how many samples were real. */
static v3 mean_gyro(const rk_window_t *w, const rk_frame_t *f, int lo, int hi, int *count)
{
    v3 sum = make(0, 0, 0);
    int n = 0;
    for (int k = lo; k < hi; k++) {
        if (hole(&w->s[k])) continue;
        sum = add(sum, gyro_at(w, f, k));
        n++;
    }
    *count = n;
    return n > 0 ? scale(sum, 1.0f / (float)n) : sum;
}

/* Degrees turned in the RK_SHOT_SWING_SPAN_SAMPLES before the impact: trapezoid of |omega| over the real time
 * between valid samples, a hole counting for its length up to 60 ms (the old code's rule for lost packets). */
static float swing_angle_deg(const rk_window_t *w, const rk_frame_t *f)
{
    const int first = I0 - RK_SHOT_SWING_SPAN_SAMPLES + 1;
    float angle = 0.0f, prev_mag = 0.0f;
    int prev = -1;
    for (int k = first; k < I0; k++) {
        if (hole(&w->s[k])) continue;
        const float m = len(gyro_at(w, f, k));
        if (prev >= 0) {
            int steps = k - prev;
            if (steps > MAX_GAP_SAMPLES) steps = MAX_GAP_SAMPLES;
            angle += (prev_mag + m) * 0.5f * ((float)steps / (float)RK_SAMPLE_RATE_HZ);
        }
        prev = k;
        prev_mag = m;
    }
    return angle * 180.0f / 3.14159265f;
}

void rk_shot_profile_default(rk_shot_profile_t *p)
{
    p->effective_radius_m = RK_SWING_RADIUS_M;
    p->right_handed = true;
    p->forehand_sign = 0;
}

static float clampf(float x, float lo, float hi) { return x < lo ? lo : (x > hi ? hi : x); }

rk_status_t rk_shot_analyze(const rk_window_t *w, const rk_frame_t *frame, const rk_quat_t *q,
                            const rk_shot_profile_t *prof, rk_shot_t *out)
{
    if (w == NULL || frame == NULL || q == NULL || prof == NULL || out == NULL ||
        !(prof->effective_radius_m > 0.0f) || !is_finite(prof->effective_radius_m)) {
        return RK_ERR_ARG;
    }
    if (!is_finite(q->w) || !is_finite(q->x) || !is_finite(q->y) || !is_finite(q->z)) return RK_ERR_DT;
    for (int k = 0; k < N; k++) {
        const rk_sample_t *s = &w->s[k];
        if (!is_finite(s->gx) || !is_finite(s->gy) || !is_finite(s->gz) || !is_finite(s->hx) || !is_finite(s->hy) ||
            !is_finite(s->hz)) {
            return RK_ERR_DT;
        }
    }
    /* The along-racket estimate needs contiguous samples (a band-pass filter and a baseline): the kick baseline and
     * the kick and ringing span. A hole there costs that one estimate, never the rest. */
    bool along_ok = true;
    for (int k = BASE_FIRST; k < BASE_END; k++) along_ok = along_ok && !hole(&w->s[k]);
    for (int k = KICK_FIRST; k < RING_END; k++) along_ok = along_ok && !hole(&w->s[k]);

    int n_pre = 0, n_post = 0;
    const v3 w_pre = mean_gyro(w, frame, PRE_FIRST, PRE_END, &n_pre);
    const v3 w_post = mean_gyro(w, frame, POST_FIRST, POST_END, &n_post);
    if (n_pre == 0 || n_post == 0) return RK_ERR_NO_DATA;
    const v3 d_w = sub(w_post, w_pre);
    const float r = prof->effective_radius_m;

    const float swing_deg = swing_angle_deg(w, frame);

    /* Racket speed at the sweet spot: rotation about the shaft (x) only spins the head in place, so only the
     * rotation across it (y, z) moves the sweet spot. */
    const float omega = len(w_pre);
    const float v_racket = sqrtf(w_pre.y * w_pre.y + w_pre.z * w_pre.z) * r;

    /* World-frame geometry at contact. */
    const v3 up = make(0, 0, 1);
    const v3 tip_w = rotate(q, make(1, 0, 0));
    const v3 normal_w = rotate(q, make(0, 0, 1));
    const v3 omega_w = rotate(q, w_pre);
    v3 v_dir = cross(omega_w, scale(tip_w, r));
    v_dir = len(v_dir) > 1e-3f ? scale(v_dir, 1.0f / len(v_dir)) : normal_w;
    const float hit_sign = dot(normal_w, v_dir) >= 0.0f ? 1.0f : -1.0f; /* which face meets the ball */
    const v3 hit_normal = scale(normal_w, hit_sign);
    const float face_angle = rk_asinf(clampf(dot(hit_normal, up), -1.0f, 1.0f));
    const float path_angle = rk_asinf(clampf(dot(v_dir, up), -1.0f, 1.0f));

    /* Stroke type. A volley is a short swing. A serve has the long axis near vertical at contact (its sign
     * depends on how the unit is mounted, so only its size counts). Otherwise the turn about the vertical decides:
     * forehand way = forehand. With a taught forehand sign the racket-frame rotation decides instead, because the
     * orientation estimate is unreliable at contact on fast swings. */
    const bool fore_turn = (omega_w.z > 0.0f) == prof->right_handed;
    const float fore_vertical = (omega > 1e-3f ? omega_w.z / omega : 0.0f) * (prof->right_handed ? 1.0f : -1.0f);
    rk_stroke_t stroke;
    if (swing_deg < RK_SHOT_VOLLEY_MAX_SWING_DEG) {
        stroke = RK_STROKE_VOLLEY;
    } else if (fabsf(dot(tip_w, up)) > RK_SHOT_SERVE_MIN_TIP_UP && omega > RK_SHOT_SERVE_MIN_OMEGA_RADS) {
        stroke = RK_STROKE_SERVE;
    } else if (prof->forehand_sign != 0) {
        const bool fore_face = w_pre.y * (float)prof->forehand_sign > 0.0f;
        stroke = !fore_face ? RK_STROKE_BACKHAND
                            : (fore_vertical < RK_SHOT_SERVE_MAX_VERTICAL ? RK_STROKE_SERVE : RK_STROKE_FOREHAND);
    } else {
        stroke = fore_turn ? RK_STROKE_FOREHAND : RK_STROKE_BACKHAND;
    }

    /* Impact location. Across the face: the roll-rate jump relative to the swing-axis jump. */
    const float impulse = fmaxf(fabsf(d_w.y), 0.5f);
    const float roll_ratio = d_w.x / impulse;
    const float impact_x_cm = clampf(-roll_ratio * RK_SHOT_LATERAL_GAIN_CM, -12.0f, 12.0f);

    /* Along the racket: frame ringing (band-pass, difference of two moving averages) on the face-normal axis of
     * the high-g channel, in g, relative to the impact strength; the sign from the handle kick. */
    float ring_norm = 0.0f, jolt = 0.0f, impact_y_cm = 0.0f;
    if (along_ok) {
        float z[RING_END - RING_FIRST];
        for (int k = RING_FIRST; k < RING_END; k++) {
            z[k - RING_FIRST] = highg_at(w, frame, k).z / RK_STANDARD_GRAVITY;
        }
        float ring_sum = 0.0f;
        int ring_count = 0;
        for (int k = 4; k < RING_END - RING_FIRST; k++) {
            const float fast = (z[k] + z[k - 1]) / 2.0f;
            const float slow = (z[k] + z[k - 1] + z[k - 2] + z[k - 3]) / 4.0f;
            const float b = fast - slow;
            ring_sum += b * b;
            ring_count++;
        }
        ring_norm = sqrtf(ring_sum / (float)ring_count) / impulse;

        /* Handle kick: velocity change along the face normal during contact, against the pre-impact level. */
        float base = 0.0f;
        for (int k = BASE_FIRST; k < BASE_END; k++) base += highg_at(w, frame, k).z;
        base /= (float)(BASE_END - BASE_FIRST);
        float dv = 0.0f;
        for (int k = KICK_FIRST; k < KICK_END; k++) {
            dv += (highg_at(w, frame, k).z - base) / (float)RK_SAMPLE_RATE_HZ; /* m/s2 x s */
        }
        jolt = dv * hit_sign / impulse; /* > 0: handle pushed back with the ball (throat); < 0: tip */
        impact_y_cm = fminf(14.0f, ring_norm * RK_SHOT_LONGITUDINAL_GAIN_CM);
        if (fabsf(jolt) < RK_SHOT_JOLT_DEADBAND) {
            impact_y_cm *= 0.3f;
        } else if (jolt > 0.0f) {
            impact_y_cm = -impact_y_cm;
        }
    }
    const float distance_cm = sqrtf(impact_x_cm * impact_x_cm + impact_y_cm * impact_y_cm);

    /* Ball speed (ESTIMATE): the speed the racket gives a still ball. Rally balls arrive with pace this leaves out. */
    const float e = RK_SHOT_ACOR_CENTER * fmaxf(0.55f, 1.0f - 0.035f * distance_cm);
    const float v_ball = (1.0f + e) * v_racket;

    /* Spin (ESTIMATE): brushing speed along the strings. */
    const v3 along = sub(v_dir, scale(hit_normal, dot(v_dir, hit_normal)));
    const float brush = v_racket * len(along);
    const float spin_rads = RK_SHOT_SPIN_GAIN * brush / RK_SHOT_BALL_RADIUS_M;

    if (!is_finite(v_ball) || !is_finite(spin_rads) || !is_finite(face_angle) || !is_finite(path_angle) || !is_finite(impact_x_cm) ||
        !is_finite(impact_y_cm)) {
        return RK_ERR_DT;
    }
    out->stroke = stroke;
    out->spin = spin_rads < RK_SHOT_FLAT_SPIN_RADS ? RK_SPIN_FLAT : (dot(along, up) > 0.0f ? RK_SPIN_TOPSPIN : RK_SPIN_SLICE);
    out->swing_speed_mps = v_racket;
    out->ball_speed_mps = v_ball;
    out->ball_spin_rads = spin_rads;
    out->face_angle_rad = face_angle;
    out->swing_path_rad = path_angle;
    out->impact_along_m = impact_y_cm / 100.0f;
    out->impact_across_m = impact_x_cm / 100.0f;
    out->swing_deg = swing_deg;
    out->vertical_spin = fore_vertical;
    out->tip_up = dot(tip_w, up);
    out->roll_ratio = roll_ratio;
    out->ring_norm = ring_norm;
    out->jolt = jolt;
    out->along_valid = along_ok;
    return RK_OK;
}
