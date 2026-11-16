/* Shot-analysis runner (firmware task 13): fixture -> one analysis line per hit. Usage: shots <fixture.bin>
 *
 * RawBlock fixtures (continuous): hits are found the way the old project's labelled-session tool found them, not by
 * rk_impact (which gates on a 10 g step at 290 dps and misses light indoor hits): a high-g peak above 4 g, peaks
 * closer than 0.6 s merged, the impact sample refined to the first sample of the largest 3-sample high-g jump
 * within +-6 samples. The orientation filter runs over the whole stream (it restarts from gravity at a gap).
 * WindowChunk fixtures: each shot is its own stream, the impact sits at RK_WINDOW_PRE_SAMPLES, and the orientation
 * starts from gravity at the window's first sample (the racket's live orientation is not in a fixture).
 * Each hit goes through the same history -> rk_window_extract -> rk_shot_analyze path the firmware uses.
 * Output is a log (floats with 4 decimals; core is bit-exact so it is stable) compared with
 * fixtures/<name>.shots.golden.txt by replay/check_shots.py. Host tool: may use the heap and libc. */
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "rk/config.h"
#include "rk/frame.h"
#include "rk/orient.h"
#include "rk/shot.h"
#include "rk/window.h"
#include "tb_proto/tb_proto.h"

#define PEAK_MPS2 (4.0f * RK_STANDARD_GRAVITY)
#define PEAK_MERGE 600u

typedef struct {
    uint32_t first;       /* running index of element 0 */
    size_t span;          /* elements */
    rk_sample_t *s;
    bool *present;
    rk_quat_t *q;         /* orientation after each present sample */
} stream_t;

static rk_scales_t scales;
static rk_frame_t frame;
static rk_history_t hist; /* ~24 KB */
static rk_window_t win;

static const char *STROKE[] = { "FH", "BH", "SV", "VO" };
static const char *SPIN[] = { "topspin", "flat", "slice" };

static void *xcalloc(size_t n, size_t sz)
{
    void *p = calloc(n, sz);
    if (p == NULL) {
        fprintf(stderr, "out of memory\n");
        exit(1);
    }
    return p;
}

static bool at(const stream_t *st, uint32_t idx, const rk_sample_t **out)
{
    if (idx < st->first || idx - st->first >= st->span || !st->present[idx - st->first]) return false;
    *out = &st->s[idx - st->first];
    return true;
}

/* Run the orientation filter over the stream, storing q after every present sample. */
static void orient_all(stream_t *st)
{
    rk_orient_t o;
    rk_orient_init(&o);
    bool have = false;
    uint32_t prev = 0;
    for (size_t k = 0; k < st->span; k++) {
        if (!st->present[k]) continue;
        rk_sample_t r;
        rk_frame_sample(&frame, &st->s[k], &r);
        const float a[3] = { r.ax, r.ay, r.az }, g[3] = { r.gx, r.gy, r.gz };
        const uint32_t idx = st->first + (uint32_t)k;
        const float dt = have ? (float)(idx - prev) / (float)RK_SAMPLE_RATE_HZ : 1.0f / (float)RK_SAMPLE_RATE_HZ;
        rk_orient_update(&o, a, g, dt);
        st->q[k] = o.q;
        prev = idx;
        have = true;
    }
}

static float hmag(const rk_sample_t *s)
{
    return sqrtf(s->hx * s->hx + s->hy * s->hy + s->hz * s->hz);
}

static float jump3(const stream_t *st, uint32_t k)
{
    const rk_sample_t *a, *b;
    if (!at(st, k, &a) || !at(st, k - 3, &b)) return -1.0f;
    const float dx = a->hx - b->hx, dy = a->hy - b->hy, dz = a->hz - b->hz;
    return sqrtf(dx * dx + dy * dy + dz * dz);
}

static void analyze_at(const stream_t *st, uint32_t i0, const char *tag)
{
    /* orientation just before contact: the latest present sample at or before i0 - 3 */
    rk_quat_t q = { 1, 0, 0, 0 };
    bool have_q = false;
    for (uint32_t k = i0 - 3; k + 1 > st->first && k + 200 > i0; k--) {
        if (k >= st->first && k - st->first < st->span && st->present[k - st->first]) {
            q = st->q[k - st->first];
            have_q = true;
            break;
        }
    }
    rk_history_init(&hist);
    const uint32_t from = i0 - RK_WINDOW_PRE_SAMPLES, to = i0 + RK_WINDOW_POST_SAMPLES - 1;
    for (uint32_t k = from; k <= to; k++) {
        const rk_sample_t *s;
        if (at(st, k, &s)) rk_history_push(&hist, k, s);
    }
    /* the window is only "ready" once its last sample exists; a lost last sample is a hole, not a reason to wait */
    const rk_sample_t *last;
    if (!at(st, to, &last)) {
        const rk_sample_t zero = { 0 };
        rk_history_push(&hist, to, &zero);
    }
    const rk_status_t ws = rk_window_extract(&hist, i0, &scales, &win);
    if (ws != RK_OK || !have_q) {
        printf("shot %s %u none window=%d\n", tag, (unsigned)i0, (int)ws);
        return;
    }
    rk_shot_profile_t prof;
    rk_shot_profile_default(&prof);
    rk_shot_t r;
    const rk_status_t as = rk_shot_analyze(&win, &frame, &q, &prof, &r);
    if (as != RK_OK) {
        printf("shot %s %u none analyze=%d missing=%u\n", tag, (unsigned)i0, (int)as, (unsigned)win.missing);
        return;
    }
    printf("shot %s %u %s %s swing=%.4f ball=%.4f spin=%.2f face=%.4f path=%.4f along=%.5f across=%.5f"
           " | turn=%.2f vert=%.4f tip=%.4f missing=%u\n",
           tag, (unsigned)i0, STROKE[r.stroke], SPIN[r.spin], (double)r.swing_speed_mps, (double)r.ball_speed_mps,
           (double)r.ball_spin_rads, (double)r.face_angle_rad, (double)r.swing_path_rad, (double)r.impact_along_m,
           (double)r.impact_across_m, (double)r.swing_deg, (double)r.vertical_spin, (double)r.tip_up,
           (unsigned)win.missing);
}

static void run_stream(stream_t *st, bool window_mode, const char *tag)
{
    orient_all(st);
    if (window_mode) {
        analyze_at(st, st->first + RK_WINDOW_PRE_SAMPLES, tag);
        return;
    }
    uint32_t peaks[256];
    size_t np = 0;
    for (size_t k = 0; k < st->span; k++) {
        if (!st->present[k] || hmag(&st->s[k]) <= PEAK_MPS2) continue;
        const uint32_t idx = st->first + (uint32_t)k;
        const rk_sample_t *p;
        if (np > 0 && idx - peaks[np - 1] < PEAK_MERGE) {
            if (at(st, peaks[np - 1], &p) && hmag(&st->s[k]) > hmag(p)) peaks[np - 1] = idx;
        } else if (np < 256) {
            peaks[np++] = idx;
        }
    }
    for (size_t n = 0; n < np; n++) {
        uint32_t best = peaks[n];
        float best_jump = -1.0f;
        for (uint32_t k = peaks[n] - 6; k <= peaks[n] + 6; k++) {
            const float j = jump3(st, k);
            if (j > best_jump) {
                best_jump = j;
                best = k;
            }
        }
        analyze_at(st, best - 2, tag);
    }
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "usage: shots <fixture.bin>\n");
        return 2;
    }
    FILE *f = fopen(argv[1], "rb");
    if (f == NULL) {
        perror(argv[1]);
        return 1;
    }
    /* read everything: (index, sample) pairs, grouped by shot id for window fixtures */
    size_t cap = 1 << 16, n = 0;
    uint32_t *idxs = xcalloc(cap, sizeof *idxs), *shots = xcalloc(cap, sizeof *shots);
    rk_sample_t *samples = xcalloc(cap, sizeof *samples);
    bool windows = false, have_scales = false;
    static uint8_t buf[TB_PROTO_MTU_PAYLOAD + 8];
    uint8_t le[2];
    while (fread(le, 1, 2, f) == 2) {
        const size_t len = (size_t)le[0] | ((size_t)le[1] << 8);
        if (len > sizeof buf || fread(buf, 1, len, f) != len) {
            fprintf(stderr, "truncated fixture\n");
            return 1;
        }
        tb_window_chunk_t wc;
        tb_raw_block_t rb;
        const tb_sample9_t *ss;
        uint32_t first, count, shot = 0;
        rk_scales_t sc;
        if (tb_peek_id(buf, len) == TB_MSG_WINDOW_CHUNK && tb_window_chunk_decode(&wc, buf, len) == TB_OK) {
            sc = (rk_scales_t){ wc.accel_scale, wc.gyro_scale, wc.highg_scale };
            ss = wc.samples; first = wc.first_sample; count = wc.samples_count; shot = wc.shot_id; windows = true;
        } else if (tb_peek_id(buf, len) == TB_MSG_RAW_BLOCK && tb_raw_block_decode(&rb, buf, len) == TB_OK) {
            sc = (rk_scales_t){ rb.accel_scale, rb.gyro_scale, rb.highg_scale };
            ss = rb.samples; first = rb.first_sample; count = rb.samples_count;
        } else {
            fprintf(stderr, "unexpected or invalid message\n");
            return 1;
        }
        if (!have_scales) {
            scales = sc;
            have_scales = true;
        }
        for (uint32_t i = 0; i < count; i++) {
            if (n == cap) {
                cap *= 2;
                idxs = realloc(idxs, cap * sizeof *idxs);
                shots = realloc(shots, cap * sizeof *shots);
                samples = realloc(samples, cap * sizeof *samples);
                if (idxs == NULL || shots == NULL || samples == NULL) return 1;
            }
            idxs[n] = first + i;
            shots[n] = shot;
            const tb_sample9_t *m = &ss[i];
            samples[n] = (rk_sample_t){ tb_sample9_ax_si(m, sc.accel_mps2_per_count), tb_sample9_ay_si(m, sc.accel_mps2_per_count),
                                        tb_sample9_az_si(m, sc.accel_mps2_per_count), tb_sample9_gx_si(m, sc.gyro_rads_per_count),
                                        tb_sample9_gy_si(m, sc.gyro_rads_per_count), tb_sample9_gz_si(m, sc.gyro_rads_per_count),
                                        tb_sample9_hx_si(m, sc.highg_mps2_per_count), tb_sample9_hy_si(m, sc.highg_mps2_per_count),
                                        tb_sample9_hz_si(m, sc.highg_mps2_per_count) };
            n++;
        }
    }
    fclose(f);
    if (n == 0) return 1;
    const float matrix[9] = RK_DEFAULT_SENSOR_TO_RACKET;
    if (rk_frame_init(&frame, matrix) != RK_OK) return 1;

    size_t a = 0;
    while (a < n) {
        size_t b = a + 1;
        while (windows && b < n && shots[b] == shots[a]) b++;
        if (!windows) b = n;
        stream_t st = { .first = idxs[a], .span = (size_t)(idxs[b - 1] - idxs[a]) + 1 };
        st.s = xcalloc(st.span, sizeof *st.s);
        st.present = xcalloc(st.span, sizeof *st.present);
        st.q = xcalloc(st.span, sizeof *st.q);
        for (size_t k = a; k < b; k++) {
            st.s[idxs[k] - st.first] = samples[k];
            st.present[idxs[k] - st.first] = true;
        }
        char tag[16];
        snprintf(tag, sizeof tag, windows ? "w%u" : "s", (unsigned)shots[a]);
        run_stream(&st, windows, tag);
        free(st.s);
        free(st.present);
        free(st.q);
        a = b;
    }
    free(idxs);
    free(shots);
    free(samples);
    return 0;
}
