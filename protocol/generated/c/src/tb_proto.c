/* GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml
 * schema sha256 7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2
 * Regenerate with `make protocol`. */
#include "tb_proto/tb_proto.h"

#include <string.h>

typedef struct { uint8_t *b; size_t cap; size_t n; int err; } wr_t;
typedef struct { const uint8_t *b; size_t len; size_t n; } rd_t;

static void put_le(wr_t *w, uint64_t v, size_t k)
{
    if (w->err != TB_OK) return;
    if (w->cap - w->n < k) { w->err = TB_ERR_CAP; return; }
    for (size_t i = 0; i < k; i++) w->b[w->n++] = (uint8_t)(v >> (8u * i));
}

static int get_le(rd_t *r, uint64_t *v, size_t k)
{
    uint64_t x = 0;
    if (r->len - r->n < k) return TB_ERR_SHORT;
    for (size_t i = 0; i < k; i++) x |= (uint64_t)r->b[r->n++] << (8u * i);
    *v = x;
    return TB_OK;
}

static void put_u8(wr_t *w, uint8_t v) { put_le(w, v, 1); }
static int get_u8(rd_t *r, uint8_t *v)
{ uint64_t x; int rc = get_le(r, &x, 1); if (rc != TB_OK) return rc; *v = (uint8_t)x; return TB_OK; }
static void put_u16(wr_t *w, uint16_t v) { put_le(w, v, 2); }
static int get_u16(rd_t *r, uint16_t *v)
{ uint64_t x; int rc = get_le(r, &x, 2); if (rc != TB_OK) return rc; *v = (uint16_t)x; return TB_OK; }
static void put_u32(wr_t *w, uint32_t v) { put_le(w, v, 4); }
static int get_u32(rd_t *r, uint32_t *v)
{ uint64_t x; int rc = get_le(r, &x, 4); if (rc != TB_OK) return rc; *v = (uint32_t)x; return TB_OK; }
static void put_u64(wr_t *w, uint64_t v) { put_le(w, v, 8); }
static int get_u64(rd_t *r, uint64_t *v)
{ uint64_t x; int rc = get_le(r, &x, 8); if (rc != TB_OK) return rc; *v = (uint64_t)x; return TB_OK; }
static void put_i16(wr_t *w, int16_t v) { put_le(w, (uint16_t)v, 2); }
static int get_i16(rd_t *r, int16_t *v)
{ uint64_t x; int rc = get_le(r, &x, 2); if (rc != TB_OK) return rc; *v = (int16_t)(uint16_t)x; return TB_OK; }
static void put_f32(wr_t *w, float v) { uint32_t u; memcpy(&u, &v, 4); put_le(w, u, 4); }
static int get_f32(rd_t *r, float *v)
{ uint64_t x; int rc = get_le(r, &x, 4); if (rc != TB_OK) return rc; uint32_t u = (uint32_t)x; memcpy(v, &u, 4); return TB_OK; }
static void put_bool(wr_t *w, bool v) { put_le(w, v ? 1u : 0u, 1); }
static int get_bool(rd_t *r, bool *v)
{ uint64_t x; int rc = get_le(r, &x, 1); if (rc != TB_OK) return rc; if (x > 1u) return TB_ERR_BOOL; *v = x == 1u; return TB_OK; }

int tb_peek_id(const uint8_t *buf, size_t len)
{
    return len < 1 ? TB_ERR_SHORT : (int)buf[0];
}

int tb_sample9_ax_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->ax = (int16_t)q;
    return TB_OK;
}

int tb_sample9_ay_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->ay = (int16_t)q;
    return TB_OK;
}

int tb_sample9_az_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->az = (int16_t)q;
    return TB_OK;
}

int tb_sample9_gx_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->gx = (int16_t)q;
    return TB_OK;
}

int tb_sample9_gy_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->gy = (int16_t)q;
    return TB_OK;
}

int tb_sample9_gz_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->gz = (int16_t)q;
    return TB_OK;
}

int tb_sample9_hx_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->hx = (int16_t)q;
    return TB_OK;
}

int tb_sample9_hy_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->hy = (int16_t)q;
    return TB_OK;
}

int tb_sample9_hz_set_si(tb_sample9_t *m, float scale_per_count, float value)
{
    float q = value / scale_per_count;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->hz = (int16_t)q;
    return TB_OK;
}

static int enc_sample9(wr_t *w, const tb_sample9_t *v)
{
    int rc = TB_OK;
    put_i16(w, v->ax);
    put_i16(w, v->ay);
    put_i16(w, v->az);
    put_i16(w, v->gx);
    put_i16(w, v->gy);
    put_i16(w, v->gz);
    put_i16(w, v->hx);
    put_i16(w, v->hy);
    put_i16(w, v->hz);
    return rc;
}

static int dec_sample9(rd_t *r, tb_sample9_t *v)
{
    int rc;
    if ((rc = get_i16(r, &v->ax)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->ay)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->az)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->gx)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->gy)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->gz)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->hx)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->hy)) != TB_OK) return rc;
    if ((rc = get_i16(r, &v->hz)) != TB_OK) return rc;
    return TB_OK;
}

int tb_shot_summary_analysis_available_swing_speed_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.01f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->analysis.as.available.swing_speed = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_analysis_available_ball_speed_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.01f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->analysis.as.available.ball_speed = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_analysis_available_ball_spin_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.1f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->analysis.as.available.ball_spin = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_analysis_available_face_angle_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->analysis.as.available.face_angle = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_analysis_available_swing_path_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->analysis.as.available.swing_path = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_analysis_available_impact_along_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->analysis.as.available.impact_along = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_analysis_available_impact_across_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->analysis.as.available.impact_across = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_sweet_available_loudness_set_si(tb_shot_summary_t *m, float value)
{
    float q = value / 0.01f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->sweet.as.available.loudness = (int16_t)q;
    return TB_OK;
}

int tb_shot_summary_encode(const tb_shot_summary_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_SHOT_SUMMARY);
    put_u32(w, m->shot_id);
    switch (m->time.tag) {
    case TB_SHOT_SUMMARY_TIME_BOOT_RELATIVE:
        put_u8(w, 0);
        put_u32(w, m->time.as.boot_relative.uptime_ms);
        break;
    case TB_SHOT_SUMMARY_TIME_WALL_CLOCK:
        put_u8(w, 1);
        put_u64(w, m->time.as.wall_clock.unix_ms);
        break;
    default: return TB_ERR_TAG;
    }
    if (!tb_detector_valid((uint32_t)m->detector)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->detector);
    switch (m->analysis.tag) {
    case TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE:
        put_u8(w, 0);
        break;
    case TB_SHOT_SUMMARY_ANALYSIS_AVAILABLE:
        put_u8(w, 1);
        if (!tb_stroke_type_valid((uint32_t)m->analysis.as.available.stroke)) return TB_ERR_ENUM;
        put_u8(w, (uint8_t)m->analysis.as.available.stroke);
        if (!tb_spin_type_valid((uint32_t)m->analysis.as.available.spin_type)) return TB_ERR_ENUM;
        put_u8(w, (uint8_t)m->analysis.as.available.spin_type);
        put_i16(w, m->analysis.as.available.swing_speed);
        put_i16(w, m->analysis.as.available.ball_speed);
        put_i16(w, m->analysis.as.available.ball_spin);
        put_i16(w, m->analysis.as.available.face_angle);
        put_i16(w, m->analysis.as.available.swing_path);
        put_i16(w, m->analysis.as.available.impact_along);
        put_i16(w, m->analysis.as.available.impact_across);
        break;
    default: return TB_ERR_TAG;
    }
    put_bool(w, m->accel_saturated);
    put_bool(w, m->gyro_saturated);
    put_bool(w, m->highg_saturated);
    put_bool(w, m->mic_clipped);
    switch (m->sweet.tag) {
    case TB_SHOT_SUMMARY_SWEET_NOT_AVAILABLE:
        put_u8(w, 0);
        break;
    case TB_SHOT_SUMMARY_SWEET_AVAILABLE:
        put_u8(w, 1);
        put_bool(w, m->sweet.as.available.is_sweet);
        put_u8(w, m->sweet.as.available.toward_frame);
        put_i16(w, m->sweet.as.available.loudness);
        break;
    default: return TB_ERR_TAG;
    }
    put_u16(w, m->sample_rate);
    put_u16(w, m->window_samples);
    put_u16(w, m->impact_index);
    put_u8(w, m->window_chunks);
    put_bool(w, m->window_gap);
    put_u32(w, m->config_crc);
    put_u32(w, m->compute_us);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_shot_summary_decode(tb_shot_summary_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_SHOT_SUMMARY) return TB_ERR_ID;
    if ((rc = get_u32(r, &m->shot_id)) != TB_OK) return rc;
    { uint8_t tag; if ((rc = get_u8(r, &tag)) != TB_OK) return rc;
      switch (tag) {
      case 0:
          m->time.tag = TB_SHOT_SUMMARY_TIME_BOOT_RELATIVE;
          if ((rc = get_u32(r, &m->time.as.boot_relative.uptime_ms)) != TB_OK) return rc;
          break;
      case 1:
          m->time.tag = TB_SHOT_SUMMARY_TIME_WALL_CLOCK;
          if ((rc = get_u64(r, &m->time.as.wall_clock.unix_ms)) != TB_OK) return rc;
          break;
      default: return TB_ERR_TAG;
      }
    }
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_detector_valid(raw)) return TB_ERR_ENUM;
      m->detector = (tb_detector_t)raw; }
    { uint8_t tag; if ((rc = get_u8(r, &tag)) != TB_OK) return rc;
      switch (tag) {
      case 0:
          m->analysis.tag = TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE;
          break;
      case 1:
          m->analysis.tag = TB_SHOT_SUMMARY_ANALYSIS_AVAILABLE;
          { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
            if (!tb_stroke_type_valid(raw)) return TB_ERR_ENUM;
            m->analysis.as.available.stroke = (tb_stroke_type_t)raw; }
          { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
            if (!tb_spin_type_valid(raw)) return TB_ERR_ENUM;
            m->analysis.as.available.spin_type = (tb_spin_type_t)raw; }
          if ((rc = get_i16(r, &m->analysis.as.available.swing_speed)) != TB_OK) return rc;
          if ((rc = get_i16(r, &m->analysis.as.available.ball_speed)) != TB_OK) return rc;
          if ((rc = get_i16(r, &m->analysis.as.available.ball_spin)) != TB_OK) return rc;
          if ((rc = get_i16(r, &m->analysis.as.available.face_angle)) != TB_OK) return rc;
          if ((rc = get_i16(r, &m->analysis.as.available.swing_path)) != TB_OK) return rc;
          if ((rc = get_i16(r, &m->analysis.as.available.impact_along)) != TB_OK) return rc;
          if ((rc = get_i16(r, &m->analysis.as.available.impact_across)) != TB_OK) return rc;
          break;
      default: return TB_ERR_TAG;
      }
    }
    if ((rc = get_bool(r, &m->accel_saturated)) != TB_OK) return rc;
    if ((rc = get_bool(r, &m->gyro_saturated)) != TB_OK) return rc;
    if ((rc = get_bool(r, &m->highg_saturated)) != TB_OK) return rc;
    if ((rc = get_bool(r, &m->mic_clipped)) != TB_OK) return rc;
    { uint8_t tag; if ((rc = get_u8(r, &tag)) != TB_OK) return rc;
      switch (tag) {
      case 0:
          m->sweet.tag = TB_SHOT_SUMMARY_SWEET_NOT_AVAILABLE;
          break;
      case 1:
          m->sweet.tag = TB_SHOT_SUMMARY_SWEET_AVAILABLE;
          if ((rc = get_bool(r, &m->sweet.as.available.is_sweet)) != TB_OK) return rc;
          if ((rc = get_u8(r, &m->sweet.as.available.toward_frame)) != TB_OK) return rc;
          if ((rc = get_i16(r, &m->sweet.as.available.loudness)) != TB_OK) return rc;
          break;
      default: return TB_ERR_TAG;
      }
    }
    if ((rc = get_u16(r, &m->sample_rate)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->window_samples)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->impact_index)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->window_chunks)) != TB_OK) return rc;
    if ((rc = get_bool(r, &m->window_gap)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->config_crc)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->compute_us)) != TB_OK) return rc;
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_window_chunk_encode(const tb_window_chunk_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_WINDOW_CHUNK);
    put_u32(w, m->shot_id);
    put_u8(w, m->index);
    put_u16(w, m->first_sample);
    put_f32(w, m->accel_scale);
    put_f32(w, m->gyro_scale);
    put_f32(w, m->highg_scale);
    if (m->samples_count > 8) return TB_ERR_COUNT;
    put_u8(w, m->samples_count);
    for (size_t i = 0; i < (size_t)m->samples_count; i++) {
        if ((rc = enc_sample9(w, &m->samples[i])) != TB_OK) return rc;
    }
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_window_chunk_decode(tb_window_chunk_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_WINDOW_CHUNK) return TB_ERR_ID;
    if ((rc = get_u32(r, &m->shot_id)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->index)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->first_sample)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->accel_scale)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->gyro_scale)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->highg_scale)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->samples_count)) != TB_OK) return rc;
    if (m->samples_count > 8) return TB_ERR_COUNT;
    for (size_t i = 0; i < (size_t)m->samples_count; i++) {
        if ((rc = dec_sample9(r, &m->samples[i])) != TB_OK) return rc;
    }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_raw_block_encode(const tb_raw_block_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_RAW_BLOCK);
    put_u32(w, m->seq);
    put_u32(w, m->first_sample);
    put_u32(w, m->gaps_total);
    put_f32(w, m->accel_scale);
    put_f32(w, m->gyro_scale);
    put_f32(w, m->highg_scale);
    if (m->samples_count > 8) return TB_ERR_COUNT;
    put_u8(w, m->samples_count);
    for (size_t i = 0; i < (size_t)m->samples_count; i++) {
        if ((rc = enc_sample9(w, &m->samples[i])) != TB_OK) return rc;
    }
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_raw_block_decode(tb_raw_block_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_RAW_BLOCK) return TB_ERR_ID;
    if ((rc = get_u32(r, &m->seq)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->first_sample)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->gaps_total)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->accel_scale)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->gyro_scale)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->highg_scale)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->samples_count)) != TB_OK) return rc;
    if (m->samples_count > 8) return TB_ERR_COUNT;
    for (size_t i = 0; i < (size_t)m->samples_count; i++) {
        if ((rc = dec_sample9(r, &m->samples[i])) != TB_OK) return rc;
    }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_tap_event_encode(const tb_tap_event_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_TAP_EVENT);
    put_u32(w, m->tap_id);
    if (!tb_tap_gesture_valid((uint32_t)m->gesture)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->gesture);
    if (!tb_tap_side_valid((uint32_t)m->side)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->side);
    put_u32(w, m->uptime_ms);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_tap_event_decode(tb_tap_event_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_TAP_EVENT) return TB_ERR_ID;
    if ((rc = get_u32(r, &m->tap_id)) != TB_OK) return rc;
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_tap_gesture_valid(raw)) return TB_ERR_ENUM;
      m->gesture = (tb_tap_gesture_t)raw; }
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_tap_side_valid(raw)) return TB_ERR_ENUM;
      m->side = (tb_tap_side_t)raw; }
    if ((rc = get_u32(r, &m->uptime_ms)) != TB_OK) return rc;
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_pose_q_set_si(tb_pose_t *m, size_t i, float value)
{
    float q = value / 3.051850947599719e-05f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->q[i] = (int16_t)q;
    return TB_OK;
}

int tb_pose_encode(const tb_pose_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_POSE);
    put_u16(w, m->seq);
    put_u32(w, m->uptime_ms);
    for (size_t i = 0; i < (size_t)4; i++) {
        put_i16(w, m->q[i]);
    }
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_pose_decode(tb_pose_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_POSE) return TB_ERR_ID;
    if ((rc = get_u16(r, &m->seq)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->uptime_ms)) != TB_OK) return rc;
    for (size_t i = 0; i < (size_t)4; i++) {
        if ((rc = get_i16(r, &m->q[i])) != TB_OK) return rc;
    }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_status_battery_fitted_voltage_set_si(tb_status_t *m, float value)
{
    float q = value / 0.001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)0 - 1.0f || q >= (float)65535 + 1.0f) return TB_ERR_RANGE;
    m->battery.as.fitted.voltage = (uint16_t)q;
    return TB_OK;
}

int tb_status_encode(const tb_status_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_STATUS);
    put_u8(w, m->fw_major);
    put_u8(w, m->fw_minor);
    put_u8(w, m->fw_patch);
    put_u8(w, m->protocol_major);
    put_u8(w, m->protocol_minor);
    put_u32(w, m->core_version);
    if (!tb_mode_valid((uint32_t)m->mode)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->mode);
    if (!tb_reset_reason_valid((uint32_t)m->reset_reason)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->reset_reason);
    put_u32(w, m->uptime_ms);
    put_bool(w, m->time_set);
    switch (m->battery.tag) {
    case TB_STATUS_BATTERY_NOT_FITTED:
        put_u8(w, 0);
        break;
    case TB_STATUS_BATTERY_FITTED:
        put_u8(w, 1);
        put_u16(w, m->battery.as.fitted.voltage);
        break;
    default: return TB_ERR_TAG;
    }
    put_bool(w, m->imu_ok);
    put_u16(w, m->imu_reinit_count);
    put_bool(w, m->mic_ok);
    put_f32(w, m->accel_full_scale);
    put_f32(w, m->gyro_full_scale);
    put_f32(w, m->highg_full_scale);
    put_u32(w, m->sample_gap_count);
    put_u32(w, m->fifo_overrun_count);
    put_u16(w, m->worst_fifo_latency_us);
    put_u8(w, m->backlog_ram);
    put_u16(w, m->backlog_flash);
    put_u32(w, m->backlog_dropped);
    put_u16(w, m->backlog_crc_errors);
    put_u32(w, m->last_compute_us);
    put_u8(w, m->ble_queue_depth);
    put_u8(w, m->ble_queue_max);
    put_u32(w, m->config_crc);
    put_bool(w, m->crash_log_available);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_status_decode(tb_status_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_STATUS) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->fw_major)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->fw_minor)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->fw_patch)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->protocol_major)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->protocol_minor)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->core_version)) != TB_OK) return rc;
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_mode_valid(raw)) return TB_ERR_ENUM;
      m->mode = (tb_mode_t)raw; }
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_reset_reason_valid(raw)) return TB_ERR_ENUM;
      m->reset_reason = (tb_reset_reason_t)raw; }
    if ((rc = get_u32(r, &m->uptime_ms)) != TB_OK) return rc;
    if ((rc = get_bool(r, &m->time_set)) != TB_OK) return rc;
    { uint8_t tag; if ((rc = get_u8(r, &tag)) != TB_OK) return rc;
      switch (tag) {
      case 0:
          m->battery.tag = TB_STATUS_BATTERY_NOT_FITTED;
          break;
      case 1:
          m->battery.tag = TB_STATUS_BATTERY_FITTED;
          if ((rc = get_u16(r, &m->battery.as.fitted.voltage)) != TB_OK) return rc;
          break;
      default: return TB_ERR_TAG;
      }
    }
    if ((rc = get_bool(r, &m->imu_ok)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->imu_reinit_count)) != TB_OK) return rc;
    if ((rc = get_bool(r, &m->mic_ok)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->accel_full_scale)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->gyro_full_scale)) != TB_OK) return rc;
    if ((rc = get_f32(r, &m->highg_full_scale)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->sample_gap_count)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->fifo_overrun_count)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->worst_fifo_latency_us)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->backlog_ram)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->backlog_flash)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->backlog_dropped)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->backlog_crc_errors)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->last_compute_us)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->ble_queue_depth)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->ble_queue_max)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->config_crc)) != TB_OK) return rc;
    if ((rc = get_bool(r, &m->crash_log_available)) != TB_OK) return rc;
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_command_response_encode(const tb_command_response_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_COMMAND_RESPONSE);
    put_u8(w, m->seq);
    put_u8(w, m->command_id);
    if (!tb_command_result_valid((uint32_t)m->result)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->result);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_command_response_decode(tb_command_response_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_COMMAND_RESPONSE) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->command_id)) != TB_OK) return rc;
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_command_result_valid(raw)) return TB_ERR_ENUM;
      m->result = (tb_command_result_t)raw; }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_crash_log_encode(const tb_crash_log_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_CRASH_LOG);
    switch (m->entry.tag) {
    case TB_CRASH_LOG_ENTRY_EMPTY:
        put_u8(w, 0);
        break;
    case TB_CRASH_LOG_ENTRY_RECORD:
        put_u8(w, 1);
        if (!tb_reset_reason_valid((uint32_t)m->entry.as.record.reason)) return TB_ERR_ENUM;
        put_u8(w, (uint8_t)m->entry.as.record.reason);
        for (size_t i = 0; i < (size_t)16; i++) {
            put_u8(w, m->entry.as.record.task_name[i]);
        }
        put_u32(w, m->entry.as.record.pc);
        put_u32(w, m->entry.as.record.uptime_ms);
        put_u32(w, m->entry.as.record.boot_count);
        break;
    default: return TB_ERR_TAG;
    }
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_crash_log_decode(tb_crash_log_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_CRASH_LOG) return TB_ERR_ID;
    { uint8_t tag; if ((rc = get_u8(r, &tag)) != TB_OK) return rc;
      switch (tag) {
      case 0:
          m->entry.tag = TB_CRASH_LOG_ENTRY_EMPTY;
          break;
      case 1:
          m->entry.tag = TB_CRASH_LOG_ENTRY_RECORD;
          { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
            if (!tb_reset_reason_valid(raw)) return TB_ERR_ENUM;
            m->entry.as.record.reason = (tb_reset_reason_t)raw; }
          for (size_t i = 0; i < (size_t)16; i++) {
              if ((rc = get_u8(r, &m->entry.as.record.task_name[i])) != TB_OK) return rc;
          }
          if ((rc = get_u32(r, &m->entry.as.record.pc)) != TB_OK) return rc;
          if ((rc = get_u32(r, &m->entry.as.record.uptime_ms)) != TB_OK) return rc;
          if ((rc = get_u32(r, &m->entry.as.record.boot_count)) != TB_OK) return rc;
          break;
      default: return TB_ERR_TAG;
      }
    }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_set_time_encode(const tb_set_time_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_SET_TIME);
    put_u8(w, m->seq);
    put_u64(w, m->unix_ms);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_set_time_decode(tb_set_time_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_SET_TIME) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    if ((rc = get_u64(r, &m->unix_ms)) != TB_OK) return rc;
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_set_shot_config_sensor_to_racket_set_si(tb_set_shot_config_t *m, size_t i, float value)
{
    float q = value / 3.051850947599719e-05f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->sensor_to_racket[i] = (int16_t)q;
    return TB_OK;
}

int tb_set_shot_config_racket_length_set_si(tb_set_shot_config_t *m, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)0 - 1.0f || q >= (float)65535 + 1.0f) return TB_ERR_RANGE;
    m->racket_length = (uint16_t)q;
    return TB_OK;
}

int tb_set_shot_config_sweet_spot_distance_set_si(tb_set_shot_config_t *m, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)0 - 1.0f || q >= (float)65535 + 1.0f) return TB_ERR_RANGE;
    m->sweet_spot_distance = (uint16_t)q;
    return TB_OK;
}

int tb_set_shot_config_swing_radius_set_si(tb_set_shot_config_t *m, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)0 - 1.0f || q >= (float)65535 + 1.0f) return TB_ERR_RANGE;
    m->swing_radius = (uint16_t)q;
    return TB_OK;
}

int tb_set_shot_config_gyro_bias_set_si(tb_set_shot_config_t *m, size_t i, float value)
{
    float q = value / 0.0001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->gyro_bias[i] = (int16_t)q;
    return TB_OK;
}

int tb_set_shot_config_accel_bias_set_si(tb_set_shot_config_t *m, size_t i, float value)
{
    float q = value / 0.001f;
    if (q != q) return TB_ERR_RANGE; /* NaN */
    q += (q >= 0.0f) ? 0.5f : -0.5f;
    if (q <= (float)-32768 - 1.0f || q >= (float)32767 + 1.0f) return TB_ERR_RANGE;
    m->accel_bias[i] = (int16_t)q;
    return TB_OK;
}

int tb_set_shot_config_encode(const tb_set_shot_config_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_SET_SHOT_CONFIG);
    put_u8(w, m->seq);
    put_u16(w, m->config_version);
    for (size_t i = 0; i < (size_t)9; i++) {
        put_i16(w, m->sensor_to_racket[i]);
    }
    if (!tb_handedness_valid((uint32_t)m->handedness)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->handedness);
    put_u16(w, m->racket_length);
    put_u16(w, m->sweet_spot_distance);
    put_u16(w, m->swing_radius);
    if (!tb_provenance_valid((uint32_t)m->swing_radius_provenance)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->swing_radius_provenance);
    for (size_t i = 0; i < (size_t)3; i++) {
        put_i16(w, m->gyro_bias[i]);
    }
    for (size_t i = 0; i < (size_t)3; i++) {
        put_i16(w, m->accel_bias[i]);
    }
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_set_shot_config_decode(tb_set_shot_config_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_SET_SHOT_CONFIG) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->config_version)) != TB_OK) return rc;
    for (size_t i = 0; i < (size_t)9; i++) {
        if ((rc = get_i16(r, &m->sensor_to_racket[i])) != TB_OK) return rc;
    }
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_handedness_valid(raw)) return TB_ERR_ENUM;
      m->handedness = (tb_handedness_t)raw; }
    if ((rc = get_u16(r, &m->racket_length)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->sweet_spot_distance)) != TB_OK) return rc;
    if ((rc = get_u16(r, &m->swing_radius)) != TB_OK) return rc;
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_provenance_valid(raw)) return TB_ERR_ENUM;
      m->swing_radius_provenance = (tb_provenance_t)raw; }
    for (size_t i = 0; i < (size_t)3; i++) {
        if ((rc = get_i16(r, &m->gyro_bias[i])) != TB_OK) return rc;
    }
    for (size_t i = 0; i < (size_t)3; i++) {
        if ((rc = get_i16(r, &m->accel_bias[i])) != TB_OK) return rc;
    }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_set_mode_encode(const tb_set_mode_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_SET_MODE);
    put_u8(w, m->seq);
    if (!tb_mode_valid((uint32_t)m->mode)) return TB_ERR_ENUM;
    put_u8(w, (uint8_t)m->mode);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_set_mode_decode(tb_set_mode_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_SET_MODE) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    { uint8_t raw; if ((rc = get_u8(r, &raw)) != TB_OK) return rc;
      if (!tb_mode_valid(raw)) return TB_ERR_ENUM;
      m->mode = (tb_mode_t)raw; }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_ack_shot_encode(const tb_ack_shot_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_ACK_SHOT);
    put_u8(w, m->seq);
    put_u32(w, m->shot_id);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_ack_shot_decode(tb_ack_shot_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_ACK_SHOT) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->shot_id)) != TB_OK) return rc;
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_request_chunks_encode(const tb_request_chunks_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_REQUEST_CHUNKS);
    put_u8(w, m->seq);
    put_u32(w, m->shot_id);
    if (m->chunks_count > 56) return TB_ERR_COUNT;
    put_u8(w, m->chunks_count);
    for (size_t i = 0; i < (size_t)m->chunks_count; i++) {
        put_u8(w, m->chunks[i]);
    }
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_request_chunks_decode(tb_request_chunks_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_REQUEST_CHUNKS) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    if ((rc = get_u32(r, &m->shot_id)) != TB_OK) return rc;
    if ((rc = get_u8(r, &m->chunks_count)) != TB_OK) return rc;
    if (m->chunks_count > 56) return TB_ERR_COUNT;
    for (size_t i = 0; i < (size_t)m->chunks_count; i++) {
        if ((rc = get_u8(r, &m->chunks[i])) != TB_OK) return rc;
    }
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_read_crash_log_encode(const tb_read_crash_log_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_READ_CRASH_LOG);
    put_u8(w, m->seq);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_read_crash_log_decode(tb_read_crash_log_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_READ_CRASH_LOG) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}

int tb_reboot_encode(const tb_reboot_t *m, uint8_t *buf, size_t cap, size_t *out_len)
{
    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;
    int rc = TB_OK;
    put_u8(w, TB_MSG_REBOOT);
    put_u8(w, m->seq);
    (void)rc;
    if (w->err != TB_OK) return w->err;
    *out_len = w->n;
    return TB_OK;
}

int tb_reboot_decode(tb_reboot_t *m, const uint8_t *buf, size_t len)
{
    rd_t r_ = { buf, len, 0 }, *r = &r_;
    int rc;
    uint8_t id;
    memset(m, 0, sizeof *m);
    if ((rc = get_u8(r, &id)) != TB_OK) return rc;
    if (id != TB_MSG_REBOOT) return TB_ERR_ID;
    if ((rc = get_u8(r, &m->seq)) != TB_OK) return rc;
    return r->n == r->len ? TB_OK : TB_ERR_LONG;
}
