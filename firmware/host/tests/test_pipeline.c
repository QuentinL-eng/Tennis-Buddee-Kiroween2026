/* Firmware task 12: the pipeline task body (FW-10, FW-11, FW-35).
 * Every fixture goes through the firmware path: raw counts -> rk_sample_from_raw (as the sampling task does) ->
 * SPSC ring -> pipe_step -> event queue. The log built from the events alone must equal the fixture's golden
 * file byte for byte (replay/FORMAT.md), and every window's packed counts must equal the fixture's raw counts.
 * Over ~300 lines on purpose: the fixture reader, log writer and slot checks belong to one harness. */
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "unity.h"

#include "pipeline.h"
#include "rk/config.h"
#include "tb_proto/tb_proto.h"

static bool active; /* a pipe is running for the current fixture */
void setUp(void) { active = false; }
void tearDown(void) {}

static const char *const FIXTURES[] = { "indoor_fh_8", "court_20261104_210141", "robot_air_forehand_fast_026",
                                        "robot_static_074", "room_labeled_22", "taps_real_jolts" };

typedef struct {
    uint32_t out_depth;
    bool release_slots; /* the consumer gives window slots back */
    bool drain;         /* the consumer reads events while samples flow */
} opts_t;

typedef struct {
    char *log;
    size_t len, cap;
    uint32_t windows_checked;
    uint32_t shots_analysed, forehands; /* windows core's shot analysis accepted; of those, typed forehand */
    pipe_stats_t total;
    uint32_t held_slots_at_end; /* slots inside events still queued when the run ended (no-drain runs) */
    uint32_t free_at_end;
} result_t;

/* run-wide state for one pipeline (one shot of a WindowChunk fixture, or a whole RawBlock fixture) */
static pipe_t pipe;
static ringbuf_t ring;
static pipe_sample_t ring_store[1024];
static evq_t outq, freeq;
static pipe_event_t out_store[512];
static uint8_t free_store[PIPE_WINDOW_SLOTS];
static pipe_window_t windows[PIPE_WINDOW_SLOTS];
typedef struct {
    bool have; /* false for indices the fixture skipped (gaps) */
    int16_t c[9];
} raw_t;
static raw_t *raw; /* the current pipeline's raw counts by (index - raw_base) */
static uint32_t raw_base, raw_n, raw_cap;

static void out(result_t *r, const char *fmt, ...) __attribute__((format(printf, 2, 3)));
static void out(result_t *r, const char *fmt, ...)
{
    char line[160];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(line, sizeof line, fmt, ap);
    va_end(ap);
    TEST_ASSERT_TRUE(n > 0 && (size_t)n < sizeof line);
    if (r->len + (size_t)n + 1 > r->cap) {
        r->cap = (r->cap + (size_t)n + 1) * 2;
        r->log = realloc(r->log, r->cap);
        TEST_ASSERT_NOT_NULL(r->log);
    }
    memcpy(r->log + r->len, line, (size_t)n + 1);
    r->len += (size_t)n;
}

static uint32_t bits(float f)
{
    uint32_t u;
    memcpy(&u, &f, sizeof u);
    return u;
}

static void check_window(result_t *r, const pipe_window_info_t *w)
{
    const pipe_window_t *win = &windows[w->slot];
    for (uint32_t i = 0; i < RK_WINDOW_SAMPLES; i++) {
        uint32_t idx = w->first_index + i; /* wraps like the core's indices */
        bool have = idx - raw_base < raw_n && raw[idx - raw_base].have;
        for (int k = 0; k < 9; k++) {
            int16_t want = have ? raw[idx - raw_base].c[k] : 0;
            TEST_ASSERT_EQUAL_INT16_MESSAGE(want, win->counts[i][k], "window counts differ from the fixture");
        }
    }
    TEST_ASSERT_EQUAL_UINT32(0, w->clamped);
    r->windows_checked++;
    if (w->shot_status == RK_OK) {
        r->shots_analysed++;
        if (w->shot.stroke == RK_STROKE_FOREHAND) r->forehands++;
    }
}

static void drain(result_t *r, const opts_t *o)
{
    pipe_event_t ev;
    while (evq_receive(&outq, &ev, 0)) {
        switch (ev.kind) {
        case PIPE_EV_RESTART: out(r, "restart %u\n", (unsigned)ev.index); break;
        case PIPE_EV_IMPACT:
            out(r, "impact %u %s %08x\n", (unsigned)ev.u.impact.sample_index,
                ev.u.impact.detector == RK_DETECTOR_MIC_CONFIRMED ? "mic_confirmed" : "highg_jump",
                (unsigned)bits(ev.u.impact.jump_mps2));
            break;
        case PIPE_EV_WINDOW:
            out(r, "ready %u %u %u\n", (unsigned)ev.u.window.first_index, (unsigned)ev.u.window.missing,
                (unsigned)ev.u.window.saturation);
            if (ev.u.window.slot != PIPE_NO_SLOT) {
                TEST_ASSERT_TRUE(ev.u.window.slot < PIPE_WINDOW_SLOTS);
                check_window(r, &ev.u.window);
                if (o->release_slots) TEST_ASSERT_TRUE(evq_send(&freeq, &ev.u.window.slot, 0));
            }
            break;
        case PIPE_EV_DROPPED: out(r, "dropped %u\n", (unsigned)ev.index); break;
        case PIPE_EV_TAP:
            out(r, "tap %u %u\n", (unsigned)ev.u.tap.last_tap_index, (unsigned)ev.u.tap.count);
            break;
        case PIPE_EV_POSE:
            out(r, "q %u %08x %08x %08x %08x\n", (unsigned)ev.index, (unsigned)bits(ev.u.q.w),
                (unsigned)bits(ev.u.q.x), (unsigned)bits(ev.u.q.y), (unsigned)bits(ev.u.q.z));
            break;
        }
    }
}

static void flush(result_t *r, const opts_t *o)
{
    while (pipe_step(&pipe, 64) > 0) {
        if (o->drain) drain(r, o);
    }
    if (o->drain) drain(r, o);
}

static void finish(result_t *r, const opts_t *o)
{
    if (!active) return;
    flush(r, o);
    if (!o->drain) {
        pipe_event_t ev;
        while (evq_receive(&outq, &ev, 0)) {
            if (ev.kind == PIPE_EV_WINDOW && ev.u.window.slot != PIPE_NO_SLOT) r->held_slots_at_end++;
        }
    }
    r->free_at_end += evq_count(&freeq);
    pipe_stats_t s = pipe_stats(&pipe);
    r->total.samples += s.samples;
    r->total.refused += s.refused;
    r->total.events_lost += s.events_lost;
    r->total.windows_lost += s.windows_lost;
    active = false;
}

/* One pipe per run, like the racket; a new WindowChunk shot restarts only the core (pipe_restart). */
static void start(const rk_scales_t *sc, const opts_t *o)
{
    TEST_ASSERT_TRUE(ringbuf_init(&ring, ring_store, sizeof ring_store[0], 1024));
    TEST_ASSERT_TRUE(evq_init(&outq, out_store, sizeof out_store[0], o->out_depth));
    TEST_ASSERT_TRUE(evq_init(&freeq, free_store, sizeof free_store[0], PIPE_WINDOW_SLOTS));
    pipe_cfg_t cfg = { .in = &ring, .out = &outq, .free_slots = &freeq, .windows = windows, .scales = *sc,
                       .matrix = RK_DEFAULT_SENSOR_TO_RACKET, .pose_every = 64 };
    TEST_ASSERT_TRUE(pipe_init(&pipe, &cfg));
    raw_n = 0;
    active = true;
}

static void push(result_t *r, const opts_t *o, uint32_t idx, const tb_sample9_t *m, const rk_scales_t *sc)
{
    const int16_t c[9] = { m->ax, m->ay, m->az, m->gx, m->gy, m->gz, m->hx, m->hy, m->hz };
    if (raw_n == 0) raw_base = idx;
    TEST_ASSERT_TRUE_MESSAGE(idx - raw_base >= raw_n && idx - raw_base < 10000000u, "fixture indices go forward");
    while (raw_n <= idx - raw_base) { /* gaps stay have = false */
        if (raw_n == raw_cap) {
            raw_cap = raw_cap ? raw_cap * 2 : 4096;
            raw = realloc(raw, raw_cap * sizeof raw[0]);
            TEST_ASSERT_NOT_NULL(raw);
        }
        raw[raw_n++].have = false;
    }
    raw[raw_n - 1].have = true;
    memcpy(raw[raw_n - 1].c, c, sizeof c);
    pipe_sample_t s = { .index = idx };
    rk_sample_from_raw(c, sc, &s.s); /* exactly the sampling task's conversion */
    TEST_ASSERT_TRUE(ringbuf_push(&ring, &s));
    if (ringbuf_count(&ring) >= 8) {
        pipe_step(&pipe, 8);
        if (o->drain) drain(r, o);
    }
}

static result_t run(const char *name, const opts_t *o)
{
    result_t r = { 0 };
    char path[512];
    snprintf(path, sizeof path, "%s/%s.bin", FIXTURE_DIR, name);
    FILE *f = fopen(path, "rb");
    TEST_ASSERT_NOT_NULL_MESSAGE(f, path);
    static uint8_t buf[TB_PROTO_MTU_PAYLOAD + 8];
    uint8_t le[2];
    bool windows_mode = false;
    uint32_t shot = 0;
    while (fread(le, 1, 2, f) == 2) {
        size_t n = (size_t)le[0] | ((size_t)le[1] << 8);
        TEST_ASSERT_TRUE(n <= sizeof buf && fread(buf, 1, n, f) == n);
        tb_window_chunk_t wc;
        tb_raw_block_t rb;
        const tb_sample9_t *samples;
        uint32_t first, count;
        rk_scales_t sc;
        if (tb_peek_id(buf, n) == TB_MSG_WINDOW_CHUNK && tb_window_chunk_decode(&wc, buf, n) == TB_OK) {
            sc = (rk_scales_t){ wc.accel_scale, wc.gyro_scale, wc.highg_scale };
            if (!active || !windows_mode || wc.shot_id != shot) {
                if (active) {
                    flush(&r, o);
                    TEST_ASSERT_TRUE(pipe_restart(&pipe, &sc));
                    raw_n = 0;
                } else {
                    start(&sc, o);
                }
                windows_mode = true;
                shot = wc.shot_id;
                out(&r, "window %u\n", (unsigned)shot);
            }
            samples = wc.samples; first = wc.first_sample; count = wc.samples_count;
        } else {
            TEST_ASSERT_TRUE(tb_peek_id(buf, n) == TB_MSG_RAW_BLOCK && tb_raw_block_decode(&rb, buf, n) == TB_OK);
            sc = (rk_scales_t){ rb.accel_scale, rb.gyro_scale, rb.highg_scale };
            if (!active) start(&sc, o);
            samples = rb.samples; first = rb.first_sample; count = rb.samples_count;
        }
        for (uint32_t i = 0; i < count; i++) push(&r, o, first + i, &samples[i], &pipe.cfg.scales);
    }
    fclose(f);
    finish(&r, o);
    return r;
}

static char *slurp(const char *path)
{
    FILE *f = fopen(path, "rb");
    TEST_ASSERT_NOT_NULL_MESSAGE(f, path);
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    rewind(f);
    char *s = malloc((size_t)n + 1);
    TEST_ASSERT_NOT_NULL(s);
    TEST_ASSERT_EQUAL_size_t((size_t)n, fread(s, 1, (size_t)n, f));
    s[n] = '\0';
    fclose(f);
    return s;
}

static void assert_golden(const char *name, const result_t *r)
{
    char path[512];
    snprintf(path, sizeof path, "%s/%s.golden.txt", FIXTURE_DIR, name);
    char *want = slurp(path);
    if (strcmp(want, r->log) != 0) {
        size_t i = 0, line = 1;
        while (want[i] != '\0' && want[i] == r->log[i]) line += want[i++] == '\n';
        char msg[600];
        snprintf(msg, sizeof msg, "%s: first difference at line %zu", name, line);
        TEST_FAIL_MESSAGE(msg);
    }
    free(want);
}

static void test_every_fixture_matches_its_golden_log(void)
{
    const opts_t o = { .out_depth = 512, .release_slots = true, .drain = true };
    for (size_t i = 0; i < sizeof FIXTURES / sizeof FIXTURES[0]; i++) {
        result_t r = run(FIXTURES[i], &o);
        assert_golden(FIXTURES[i], &r);
        TEST_ASSERT_EQUAL_UINT32(0, r.total.refused);
        TEST_ASSERT_EQUAL_UINT32(0, r.total.events_lost);
        TEST_ASSERT_EQUAL_UINT32(0, r.total.windows_lost);
        printf("%s: %u samples, %u windows checked\n", FIXTURES[i], (unsigned)r.total.samples,
               (unsigned)r.windows_checked);
        free(r.log);
    }
}

static void test_indoor_has_eight_windows_with_counts(void)
{
    const opts_t o = { .out_depth = 512, .release_slots = true, .drain = true };
    result_t r = run("indoor_fh_8", &o);
    TEST_ASSERT_EQUAL_UINT32(8, r.windows_checked);
    /* firmware task 13: core analyses every window on the racket path; the user labelled all 8 as forehands
     * (held out: the old rules were tuned on a different session) */
    TEST_ASSERT_EQUAL_UINT32(8, r.shots_analysed);
    TEST_ASSERT_EQUAL_UINT32(8, r.forehands);
    free(r.log);
}

static void test_no_free_slot_still_reports_the_window(void)
{
    /* the consumer never gives slots back: after PIPE_WINDOW_SLOTS windows the rest go out with no counts, are
     * counted, and the log is unchanged */
    const opts_t o = { .out_depth = 512, .release_slots = false, .drain = true };
    result_t r = run("court_20261104_210141", &o);
    assert_golden("court_20261104_210141", &r);
    TEST_ASSERT_EQUAL_UINT32(PIPE_WINDOW_SLOTS, r.windows_checked);
    TEST_ASSERT_TRUE(r.total.windows_lost > 0);
    free(r.log);
}

static void test_full_event_queue_counts_losses_and_keeps_slots(void)
{
    /* nobody reads events: the queue fills, losses are counted, and no window slot leaks */
    const opts_t o = { .out_depth = 4, .release_slots = false, .drain = false };
    result_t r = run("court_20261104_210141", &o);
    TEST_ASSERT_TRUE(r.total.events_lost > 0);
    TEST_ASSERT_EQUAL_UINT32(PIPE_WINDOW_SLOTS, r.free_at_end + r.held_slots_at_end);
    free(r.log);
}

static void test_repeated_index_is_refused_and_counted(void)
{
    const rk_scales_t sc = { 0.001f, 0.001f, 0.01f };
    const opts_t o = { .out_depth = 16, .release_slots = true, .drain = false };
    start(&sc, &o);
    pipe_sample_t s = { .index = 5, .s = { 0, 0, 9.8f, 0, 0, 0, 0, 0, 9.8f } };
    TEST_ASSERT_TRUE(ringbuf_push(&ring, &s));
    TEST_ASSERT_TRUE(ringbuf_push(&ring, &s));
    TEST_ASSERT_EQUAL_UINT32(2, pipe_step(&pipe, 10));
    TEST_ASSERT_EQUAL_UINT32(1, pipe_stats(&pipe).samples);
    TEST_ASSERT_EQUAL_UINT32(1, pipe_stats(&pipe).refused);
    TEST_ASSERT_EQUAL_UINT32(0, pipe_step(&pipe, 10)); /* empty ring: nothing, no block */
    active = false;
}

static evq_t micq;
static uint32_t mic_store[8];

/* a still racket with one 4 g high-g step at `jump_at`; returns the impact events seen */
#define BLOCK_RADS 3.0f /* a block: above the 2 rad/s mic swing gate, below the 290 dps high-g gate */

static uint32_t run_mic(uint32_t jump_at, int mic_at, float gz, rk_impact_t *got)
{
    const rk_scales_t sc = { 0.001f, 0.001f, 0.01f };
    const opts_t o = { .out_depth = 512, .release_slots = true, .drain = false };
    start(&sc, &o);
    TEST_ASSERT_TRUE(evq_init(&micq, mic_store, sizeof mic_store[0], 8));
    pipe.cfg.mic_in = &micq;
    uint32_t impacts = 0;
    for (uint32_t i = 0; i < 1000; i++) {
        pipe_sample_t s = { .index = i, .s = { 0, 0, 9.80665f, 0, 0, gz, 0, 0, 9.80665f } };
        if (i >= jump_at) s.s.hz += 4.0f * 9.80665f; /* a step: one jump of 4 g, below the 10 g detector */
        TEST_ASSERT_TRUE(ringbuf_push(&ring, &s));
        if (mic_at >= 0 && i == (uint32_t)mic_at + 8u) { /* the audio task reports ~8 ms late */
            const uint32_t m = (uint32_t)mic_at;
            TEST_ASSERT_TRUE(evq_send(&micq, &m, 0));
        }
        pipe_step(&pipe, 16);
        pipe_event_t ev;
        while (evq_receive(&outq, &ev, 0)) {
            if (ev.kind == PIPE_EV_IMPACT) got[impacts++] = ev.u.impact;
            if (ev.kind == PIPE_EV_WINDOW && ev.u.window.slot != PIPE_NO_SLOT) evq_send(&freeq, &ev.u.window.slot, 0);
        }
    }
    active = false;
    return impacts;
}

static void test_mic_trigger_confirmed_by_a_small_jump(void)
{
    rk_impact_t got[4];
    TEST_ASSERT_EQUAL_UINT32(1, run_mic(500, 503, BLOCK_RADS, got));
    TEST_ASSERT_EQUAL_INT(RK_DETECTOR_MIC_CONFIRMED, got[0].detector);
    TEST_ASSERT_EQUAL_UINT32(500, got[0].sample_index); /* the jump's sample, not the mic's */
    TEST_ASSERT_EQUAL_UINT32(1, pipe_stats(&pipe).mic_triggers);
}

static void test_small_jump_or_mic_alone_is_no_hit(void)
{
    rk_impact_t got[4];
    TEST_ASSERT_EQUAL_UINT32(0, run_mic(500, -1, BLOCK_RADS, got));  /* jump, no sound */
    TEST_ASSERT_EQUAL_UINT32(0, run_mic(2000, 500, BLOCK_RADS, got)); /* sound (a shout), no jump */
    TEST_ASSERT_EQUAL_UINT32(0, run_mic(500, 500 + RK_MIC_CONFIRM_SAMPLES + 5, BLOCK_RADS, got)); /* too far apart */
}

/* Bench 2026-11-12: single taps on a still racket (click + 4-8 g jolt) came back as hits. */
static void test_tap_on_still_racket_is_no_hit(void)
{
    rk_impact_t got[4];
    TEST_ASSERT_EQUAL_UINT32(0, run_mic(500, 503, 0.0f, got));
}

static void test_init_rejects_missing_parts(void)
{
    pipe_t p;
    TEST_ASSERT_FALSE(pipe_init(&p, NULL));
    pipe_cfg_t cfg = { .in = &ring, .out = &outq, .free_slots = &freeq, .windows = NULL,
                       .scales = { 0.001f, 0.001f, 0.01f }, .matrix = RK_DEFAULT_SENSOR_TO_RACKET };
    TEST_ASSERT_FALSE(pipe_init(&p, &cfg));
    cfg.windows = windows;
    cfg.scales.gyro_rads_per_count = 0.0f; /* core refuses a zero scale */
    TEST_ASSERT_TRUE(evq_init(&freeq, free_store, sizeof free_store[0], PIPE_WINDOW_SLOTS));
    TEST_ASSERT_FALSE(pipe_init(&p, &cfg));
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_every_fixture_matches_its_golden_log);
    RUN_TEST(test_indoor_has_eight_windows_with_counts);
    RUN_TEST(test_no_free_slot_still_reports_the_window);
    RUN_TEST(test_full_event_queue_counts_losses_and_keeps_slots);
    RUN_TEST(test_repeated_index_is_refused_and_counted);
    RUN_TEST(test_mic_trigger_confirmed_by_a_small_jump);
    RUN_TEST(test_small_jump_or_mic_alone_is_no_hit);
    RUN_TEST(test_tap_on_still_racket_is_no_hit);
    RUN_TEST(test_init_rejects_missing_parts);
    free(raw);
    return UNITY_END();
}
