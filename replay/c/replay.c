/* C fixture replay runner (format: replay/FORMAT.md). Usage: replay <fixture.bin> */
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "rk/config.h"
#include "rk/pipeline.h"
#include "tb_proto/tb_proto.h"

static rk_pipeline_t pipe;
static const float MATRIX[9] = RK_DEFAULT_SENSOR_TO_RACKET;

static uint32_t bits(float f)
{
    uint32_t u;
    memcpy(&u, &f, sizeof u);
    return u;
}

static bool same_scales(const rk_scales_t *a, const rk_scales_t *b)
{
    return bits(a->accel_mps2_per_count) == bits(b->accel_mps2_per_count) &&
           bits(a->gyro_rads_per_count) == bits(b->gyro_rads_per_count) &&
           bits(a->highg_mps2_per_count) == bits(b->highg_mps2_per_count);
}

static void feed(uint32_t idx, const tb_sample9_t *s, const rk_scales_t *sc)
{
    rk_sample_t si = {
        tb_sample9_ax_si(s, sc->accel_mps2_per_count), tb_sample9_ay_si(s, sc->accel_mps2_per_count),
        tb_sample9_az_si(s, sc->accel_mps2_per_count), tb_sample9_gx_si(s, sc->gyro_rads_per_count),
        tb_sample9_gy_si(s, sc->gyro_rads_per_count), tb_sample9_gz_si(s, sc->gyro_rads_per_count),
        tb_sample9_hx_si(s, sc->highg_mps2_per_count), tb_sample9_hy_si(s, sc->highg_mps2_per_count),
        tb_sample9_hz_si(s, sc->highg_mps2_per_count),
    };
    rk_pipeline_events_t ev;
    if (rk_pipeline_feed(&pipe, idx, &si, &ev) != RK_OK) {
        fprintf(stderr, "pipeline refused sample %u\n", (unsigned)idx);
        exit(1);
    }
    if (ev.orient_restarted) printf("restart %u\n", (unsigned)idx);
    if (ev.impact) {
        printf("impact %u %s %08x\n", (unsigned)ev.impact_event.sample_index,
               ev.impact_event.detector == RK_DETECTOR_MIC_CONFIRMED ? "mic_confirmed" : "highg_jump",
               (unsigned)bits(ev.impact_event.jump_mps2));
    }
    if (ev.window_ready) {
        printf("ready %u %u %u\n", (unsigned)pipe.window.first_index, (unsigned)pipe.window.missing,
               (unsigned)pipe.window.saturation);
    }
    if (ev.window_dropped) printf("dropped %u\n", (unsigned)idx);
    if (ev.tap) printf("tap %u %u\n", (unsigned)ev.tap_event.last_tap_index, (unsigned)ev.tap_event.count);
    if (idx % 64u == 0u) {
        printf("q %u %08x %08x %08x %08x\n", (unsigned)idx, (unsigned)bits(pipe.orient.q.w),
               (unsigned)bits(pipe.orient.q.x), (unsigned)bits(pipe.orient.q.y), (unsigned)bits(pipe.orient.q.z));
    }
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "usage: replay <fixture.bin>\n");
        return 2;
    }
    FILE *f = fopen(argv[1], "rb");
    if (f == NULL) {
        perror(argv[1]);
        return 1;
    }
    static uint8_t buf[TB_PROTO_MTU_PAYLOAD + 8];
    bool started = false, windows = false;
    uint32_t shot = 0;
    rk_scales_t scales = { 0, 0, 0 };
    uint8_t len_le[2];
    while (fread(len_le, 1, 2, f) == 2) {
        size_t n = (size_t)len_le[0] | ((size_t)len_le[1] << 8);
        if (n > sizeof buf || fread(buf, 1, n, f) != n) {
            fprintf(stderr, "truncated fixture\n");
            return 1;
        }
        tb_window_chunk_t wc;
        tb_raw_block_t rb;
        const tb_sample9_t *samples;
        uint32_t first, count;
        rk_scales_t sc;
        if (tb_peek_id(buf, n) == TB_MSG_WINDOW_CHUNK && tb_window_chunk_decode(&wc, buf, n) == TB_OK) {
            sc = (rk_scales_t){ wc.accel_scale, wc.gyro_scale, wc.highg_scale };
            if (!windows || !started || wc.shot_id != shot) {
                windows = started = true;
                shot = wc.shot_id;
                scales = sc;
                if (rk_pipeline_init(&pipe, &scales, MATRIX) != RK_OK) return 1;
                printf("window %u\n", (unsigned)shot);
            }
            samples = wc.samples; first = wc.first_sample; count = wc.samples_count;
        } else if (tb_peek_id(buf, n) == TB_MSG_RAW_BLOCK && tb_raw_block_decode(&rb, buf, n) == TB_OK) {
            sc = (rk_scales_t){ rb.accel_scale, rb.gyro_scale, rb.highg_scale };
            if (!started) {
                started = true;
                scales = sc;
                if (rk_pipeline_init(&pipe, &scales, MATRIX) != RK_OK) return 1;
            }
            samples = rb.samples; first = rb.first_sample; count = rb.samples_count;
        } else {
            fprintf(stderr, "unexpected or invalid message\n");
            return 1;
        }
        if (!same_scales(&sc, &scales)) {
            fprintf(stderr, "scales change inside one pipeline\n");
            return 1;
        }
        for (uint32_t i = 0; i < count; i++) {
            feed(first + i, &samples[i], &scales);
        }
    }
    fclose(f);
    return 0;
}
