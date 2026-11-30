#include "link_sm.h"

#include <string.h>

#define SCALES_BYTES 12u
#define WINDOW_BYTES (RK_WINDOW_SAMPLES * 9u * 2u)

static void put_f32(uint8_t *p, float f)
{
    uint32_t u;
    memcpy(&u, &f, 4);
    for (int i = 0; i < 4; i++) p[i] = (uint8_t)(u >> (8 * i));
}

static float get_f32(const uint8_t *p)
{
    uint32_t u = (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
    float f;
    memcpy(&f, &u, 4);
    return f;
}

int link_pack_shot(const tb_shot_summary_t *summary, const int16_t counts[RK_WINDOW_SAMPLES][9],
                   const rk_scales_t *scales, uint8_t *out, size_t cap)
{
    size_t slen = 0;
    if (cap < 2u + TB_SHOT_SUMMARY_MAX_SIZE + SCALES_BYTES + WINDOW_BYTES) return -1;
    if (tb_shot_summary_encode(summary, out + 2, TB_SHOT_SUMMARY_MAX_SIZE, &slen) != TB_OK) return -1;
    out[0] = (uint8_t)slen;
    out[1] = (uint8_t)(slen >> 8);
    uint8_t *p = out + 2 + slen;
    put_f32(p, scales->accel_mps2_per_count);
    put_f32(p + 4, scales->gyro_rads_per_count);
    put_f32(p + 8, scales->highg_mps2_per_count);
    p += SCALES_BYTES;
    for (uint32_t k = 0; k < RK_WINDOW_SAMPLES; k++) {
        for (int c = 0; c < 9; c++) {
            uint16_t v = (uint16_t)counts[k][c];
            *p++ = (uint8_t)v;
            *p++ = (uint8_t)(v >> 8);
        }
    }
    return (int)(p - out);
}

void link_sm_init(link_sm_t *l, backlog_t *backlog, const link_tx_t *tx)
{
    memset(l, 0, sizeof *l);
    l->backlog = backlog;
    l->tx = *tx;
}

void link_sm_connected(link_sm_t *l, bool up, uint32_t now_ms)
{
    l->connected = up;
    l->next = 0; /* restart the shot in flight: the app may have lost any part of it */
    l->resend = 0;
    l->last_sent_ms = now_ms;
}

static size_t summary_len(const link_sm_t *l)
{
    return (size_t)l->payload[0] | ((size_t)l->payload[1] << 8);
}

static bool emit(link_sm_t *l, const uint8_t *msg, size_t len)
{
    const bool ok = l->tx.send(l->tx.ctx, msg, len) == 0;
    if (!ok) l->tx_blocked = true; /* the transmit queue is full: the raw extension must not push in behind us */
    return ok;
}

/* Encode packet `n` (0 = summary, 1.. = chunk n-1) and try to send it. True if the transmit queue took it. */
static bool send_packet(link_sm_t *l, uint32_t n)
{
    const size_t slen = summary_len(l);
    if (n == 0) return emit(l, l->payload + 2, slen);
    const uint32_t chunk = n - 1u;
    const uint8_t *sc = l->payload + 2 + slen;
    const uint8_t *w = sc + SCALES_BYTES + (size_t)chunk * LINK_SAMPLES_PER_CHUNK * 9u * 2u;
    tb_window_chunk_t m;
    memset(&m, 0, sizeof m);
    m.shot_id = l->rec.shot_id;
    m.index = (uint8_t)chunk;
    m.first_sample = (uint16_t)(chunk * LINK_SAMPLES_PER_CHUNK);
    m.accel_scale = get_f32(sc);
    m.gyro_scale = get_f32(sc + 4);
    m.highg_scale = get_f32(sc + 8);
    m.samples_count = LINK_SAMPLES_PER_CHUNK;
    for (uint32_t k = 0; k < LINK_SAMPLES_PER_CHUNK; k++) {
        int16_t v[9];
        for (int c = 0; c < 9; c++) {
            const uint8_t *q = w + (k * 9u + (uint32_t)c) * 2u;
            v[c] = (int16_t)(uint16_t)((uint16_t)q[0] | ((uint16_t)q[1] << 8));
        }
        m.samples[k] = (tb_sample9_t){ v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8] };
    }
    uint8_t buf[TB_WINDOW_CHUNK_MAX_SIZE];
    size_t len = 0;
    if (tb_window_chunk_encode(&m, buf, sizeof buf, &len) != TB_OK) return true; /* cannot happen; skip, never loop */
    return emit(l, buf, len);
}

/* A record can be delivered only if its payload is a whole packed shot whose ShotSummary carries the shot id the
 * record is stored under: chunks, AckShot and RequestChunks all go by that id. With two different ids the app could
 * never complete or ack the shot, and it would be re-sent for ever in front of every other shot (pbt-findings #3). */
static bool record_is_sound(const link_sm_t *l, uint32_t len)
{
    if (len < 2u) return false;
    const size_t slen = summary_len(l);
    if (slen == 0 || slen > TB_SHOT_SUMMARY_MAX_SIZE || len != 2u + slen + SCALES_BYTES + WINDOW_BYTES) return false;
    tb_shot_summary_t sum;
    if (tb_shot_summary_decode(&sum, l->payload + 2, slen) != TB_OK) return false;
    return sum.shot_id == l->rec.shot_id;
}

static bool load_next_record(link_sm_t *l, uint32_t now_ms)
{
    int n;
    for (;;) {
        if (!backlog_oldest(l->backlog, &l->rec)) return false;
        n = backlog_read(l->backlog, l->rec.seq, l->payload, sizeof l->payload);
        if (n < 0) return false;
        if (record_is_sound(l, (uint32_t)n)) break;
        l->rejected++;
        if (backlog_reject(l->backlog, l->rec.seq) == BACKLOG_ERR_UNKNOWN) return false; /* cannot happen; never loop */
    }
    l->len = (uint32_t)n;
    l->in_flight = true;
    l->next = 0;
    l->resend = 0;
    l->last_sent_ms = now_ms;
    return true;
}

void link_sm_poll(link_sm_t *l, uint32_t now_ms)
{
    l->tx_blocked = false;
    if (!l->connected) return;
    if (!l->in_flight && !load_next_record(l, now_ms)) return;
    for (;;) {
        if (l->resend != 0) {
            uint32_t chunk = 0;
            while (!(l->resend & ((uint64_t)1 << chunk))) chunk++;
            if (!send_packet(l, chunk + 1u)) return;
            l->resend &= ~((uint64_t)1 << chunk);
            l->last_sent_ms = now_ms;
        } else if (l->next <= LINK_CHUNKS) {
            if (!send_packet(l, l->next)) return;
            l->next++;
            l->last_sent_ms = now_ms;
        } else if (now_ms - l->last_sent_ms >= RK_LINK_RESEND_MS) {
            l->next = 0; /* no ack: the app may have lost the shot or the ack itself; send everything again */
            l->resends++;
        } else {
            return; /* everything sent, waiting for the ack */
        }
    }
}

tb_command_result_t link_sm_on_ack(link_sm_t *l, uint32_t shot_id)
{
    if (!l->in_flight || l->rec.shot_id != shot_id) return TB_COMMAND_RESULT_UNKNOWN_SHOT;
    int rc = backlog_ack(l->backlog, l->rec.seq);
    l->in_flight = false;
    return rc == BACKLOG_OK ? TB_COMMAND_RESULT_OK : TB_COMMAND_RESULT_STORAGE_ERROR;
}

tb_command_result_t link_sm_on_request_chunks(link_sm_t *l, uint32_t shot_id, const uint8_t *chunks, size_t n)
{
    if (!l->in_flight || l->rec.shot_id != shot_id) return TB_COMMAND_RESULT_UNKNOWN_SHOT;
    for (size_t i = 0; i < n; i++) {
        if (chunks[i] >= LINK_CHUNKS) return TB_COMMAND_RESULT_OUT_OF_RANGE;
    }
    for (size_t i = 0; i < n; i++) l->resend |= (uint64_t)1 << chunks[i];
    return TB_COMMAND_RESULT_OK;
}

bool link_sm_drained(const link_sm_t *l)
{
    return l->connected && !l->tx_blocked && l->resend == 0 && (!l->in_flight || l->next > LINK_CHUNKS);
}
