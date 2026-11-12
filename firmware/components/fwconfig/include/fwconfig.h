/* Shot config on the racket (FW-19): calibration (sensor-to-racket matrix, biases), racket profile, handedness.
 * Stored form = the encoded protocol SetShotConfig message with seq = 0, followed by its CRC-32. That CRC is the
 * `config_crc` reported in Status and stamped on every ShotSummary; the app computes it the same way. */
#ifndef FWCONFIG_H
#define FWCONFIG_H

#include <stdint.h>

#include "kvstore.h"
#include "tb_proto/tb_proto.h"

#define FWCONFIG_VERSION 1u   /* config_version this firmware understands */
#define FWCONFIG_KEY "shotcfg"

typedef enum {
    FWCONFIG_FROM_STORE = 0,  /* a valid stored config */
    FWCONFIG_DEFAULTS_NONE,   /* nothing stored yet */
    FWCONFIG_DEFAULTS_CORRUPT /* stored bytes failed CRC, decode or validation: defaults used, corruption reported */
} fwconfig_source_t;

typedef struct {
    tb_set_shot_config_t msg; /* seq = 0 */
    uint32_t crc;
    float matrix[9];          /* sensor-to-racket, SI, validated by rk_frame_init */
} fwconfig_t;

/* CRC of a config as both racket and app define it: rk_crc32 of the encoded message with seq = 0. */
uint32_t fwconfig_crc(const tb_set_shot_config_t *msg);

/* Defaults from core/config.h (default matrix, measured geometry, assumed swing radius), right-handed. */
void fwconfig_defaults(fwconfig_t *out);

/* Validate a SetShotConfig from the app; on success persist it, then make it current.
 * Returns the protocol CommandResult: OK, BAD_VERSION, OUT_OF_RANGE or STORAGE_ERROR. On any failure *cfg is
 * unchanged. */
tb_command_result_t fwconfig_apply(fwconfig_t *cfg, const tb_set_shot_config_t *msg, const kvstore_t *kv);

/* Boot: the stored config if valid, else defaults. */
fwconfig_source_t fwconfig_load(fwconfig_t *out, const kvstore_t *kv);

#endif /* FWCONFIG_H */
