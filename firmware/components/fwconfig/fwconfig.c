#include "fwconfig.h"

#include <string.h>

#include "rk/config.h"
#include "rk/crc32.h"
#include "rk/frame.h"

#define BLOB_MAX (TB_SET_SHOT_CONFIG_MAX_SIZE + 4u)

static int encode(const tb_set_shot_config_t *msg, uint8_t *buf, size_t *len)
{
    tb_set_shot_config_t m = *msg;
    m.seq = 0; /* seq is per command, not part of the configuration */
    return tb_set_shot_config_encode(&m, buf, TB_SET_SHOT_CONFIG_MAX_SIZE, len);
}

uint32_t fwconfig_crc(const tb_set_shot_config_t *msg)
{
    uint8_t buf[TB_SET_SHOT_CONFIG_MAX_SIZE];
    size_t len = 0;
    if (encode(msg, buf, &len) != TB_OK) return 0;
    return rk_crc32(buf, len);
}

/* Check a config and derive its SI matrix. Returns OK, BAD_VERSION or OUT_OF_RANGE. */
static tb_command_result_t validate(const tb_set_shot_config_t *m, float matrix[9])
{
    if (m->config_version != FWCONFIG_VERSION) return TB_COMMAND_RESULT_BAD_VERSION;
    for (size_t i = 0; i < 9; i++) matrix[i] = tb_set_shot_config_sensor_to_racket_si(m, i);
    rk_frame_t f;
    if (rk_frame_init(&f, matrix) != RK_OK) return TB_COMMAND_RESULT_OUT_OF_RANGE; /* a reflection or skew */
    const float len = tb_set_shot_config_racket_length_si(m);
    const float sweet = tb_set_shot_config_sweet_spot_distance_si(m);
    const float radius = tb_set_shot_config_swing_radius_si(m);
    if (!(len > 0.3f && len < 1.0f) || !(sweet > 0.0f && sweet < len) || !(radius > sweet && radius < 3.0f)) {
        return TB_COMMAND_RESULT_OUT_OF_RANGE;
    }
    return TB_COMMAND_RESULT_OK;
}

void fwconfig_defaults(fwconfig_t *out)
{
    static const float DEFAULT_MATRIX[9] = RK_DEFAULT_SENSOR_TO_RACKET;
    memset(out, 0, sizeof *out);
    tb_set_shot_config_t *m = &out->msg;
    m->config_version = FWCONFIG_VERSION;
    for (size_t i = 0; i < 9; i++) tb_set_shot_config_sensor_to_racket_set_si(m, i, DEFAULT_MATRIX[i]);
    m->handedness = TB_HANDEDNESS_RIGHT;
    tb_set_shot_config_racket_length_set_si(m, RK_RACKET_LENGTH_M);
    tb_set_shot_config_sweet_spot_distance_set_si(m, RK_SWEET_SPOT_DISTANCE_M);
    tb_set_shot_config_swing_radius_set_si(m, RK_SWING_RADIUS_M);
    m->swing_radius_provenance = TB_PROVENANCE_ASSUMED; /* RK_SWING_RADIUS_M is assumed until the swing-radius calibration fits it */
    for (size_t i = 0; i < 9; i++) out->matrix[i] = tb_set_shot_config_sensor_to_racket_si(m, i);
    out->crc = fwconfig_crc(m);
}

tb_command_result_t fwconfig_apply(fwconfig_t *cfg, const tb_set_shot_config_t *msg, const kvstore_t *kv)
{
    float matrix[9];
    tb_command_result_t r = validate(msg, matrix);
    if (r != TB_COMMAND_RESULT_OK) return r;
    uint8_t blob[BLOB_MAX];
    size_t len = 0;
    if (encode(msg, blob, &len) != TB_OK) return TB_COMMAND_RESULT_OUT_OF_RANGE;
    const uint32_t crc = rk_crc32(blob, len);
    for (int i = 0; i < 4; i++) blob[len + (size_t)i] = (uint8_t)(crc >> (8 * i));
    if (kv->set(kv->ctx, FWCONFIG_KEY, blob, len + 4u) != KV_OK) return TB_COMMAND_RESULT_STORAGE_ERROR;
    cfg->msg = *msg;
    cfg->msg.seq = 0;
    cfg->crc = crc;
    memcpy(cfg->matrix, matrix, sizeof matrix);
    return TB_COMMAND_RESULT_OK;
}

fwconfig_source_t fwconfig_load(fwconfig_t *out, const kvstore_t *kv)
{
    uint8_t blob[BLOB_MAX];
    size_t len = sizeof blob;
    int rc = kv->get(kv->ctx, FWCONFIG_KEY, blob, &len);
    fwconfig_defaults(out);
    if (rc == KV_NOT_FOUND) return FWCONFIG_DEFAULTS_NONE;
    if (rc != KV_OK || len < 5u) return FWCONFIG_DEFAULTS_CORRUPT;
    const size_t body = len - 4u;
    const uint32_t stored = (uint32_t)blob[body] | ((uint32_t)blob[body + 1] << 8) |
                            ((uint32_t)blob[body + 2] << 16) | ((uint32_t)blob[body + 3] << 24);
    tb_set_shot_config_t m;
    float matrix[9];
    if (rk_crc32(blob, body) != stored || tb_set_shot_config_decode(&m, blob, body) != TB_OK ||
        validate(&m, matrix) != TB_COMMAND_RESULT_OK) {
        return FWCONFIG_DEFAULTS_CORRUPT;
    }
    out->msg = m;
    out->crc = stored;
    memcpy(out->matrix, matrix, sizeof matrix);
    return FWCONFIG_FROM_STORE;
}
