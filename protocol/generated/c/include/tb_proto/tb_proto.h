/* GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml
 * schema sha256 7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2
 * Regenerate with `make protocol`. */
#ifndef TB_PROTO_H
#define TB_PROTO_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define TB_PROTO_MAJOR 2
#define TB_PROTO_MINOR 1
#define TB_PROTO_SCHEMA_SHA256 "7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2"
#define TB_PROTO_MTU_PAYLOAD 182u

typedef enum {
    TB_OK = 0, /* success */
    TB_ERR_CAP = -1, /* output buffer too small */
    TB_ERR_SHORT = -2, /* input ended early */
    TB_ERR_LONG = -3, /* trailing bytes after message */
    TB_ERR_ID = -4, /* wrong message id */
    TB_ERR_ENUM = -5, /* unknown enum value */
    TB_ERR_TAG = -6, /* unknown variant tag */
    TB_ERR_BOOL = -7, /* bool byte not 0 or 1 */
    TB_ERR_COUNT = -8, /* array count above maximum */
    TB_ERR_RANGE = -9, /* value does not fit the wire type */
    TB_ERR_VERSION = -10, /* peer speaks a different protocol major version */
} tb_err_t;

/* Returns the message id of an encoded message, or TB_ERR_SHORT. */
int tb_peek_id(const uint8_t *buf, size_t len);

typedef enum {
    TB_STROKE_TYPE_FOREHAND = 0,
    TB_STROKE_TYPE_BACKHAND = 1,
    TB_STROKE_TYPE_SERVE = 2,
    TB_STROKE_TYPE_VOLLEY = 3,
    TB_STROKE_TYPE_UNKNOWN = 255,
} tb_stroke_type_t;
static inline bool tb_stroke_type_valid(uint32_t v)
{ switch (v) { case 0: case 1: case 2: case 3: case 255: return true; default: return false; } }

typedef enum {
    TB_SPIN_TYPE_TOPSPIN = 0,
    TB_SPIN_TYPE_FLAT = 1,
    TB_SPIN_TYPE_SLICE = 2,
    TB_SPIN_TYPE_UNKNOWN = 255,
} tb_spin_type_t;
static inline bool tb_spin_type_valid(uint32_t v)
{ switch (v) { case 0: case 1: case 2: case 255: return true; default: return false; } }

typedef enum {
    TB_DETECTOR_HIGHG_JUMP = 0,
    TB_DETECTOR_MIC_CONFIRMED = 1,
} tb_detector_t;
static inline bool tb_detector_valid(uint32_t v)
{ switch (v) { case 0: case 1: return true; default: return false; } }

typedef enum {
    TB_MODE_PRODUCTION = 0,
    TB_MODE_RAW_DEBUG = 1,
} tb_mode_t;
static inline bool tb_mode_valid(uint32_t v)
{ switch (v) { case 0: case 1: return true; default: return false; } }

typedef enum {
    TB_TAP_GESTURE_SINGLE = 1,
    TB_TAP_GESTURE_DOUBLE = 2,
    TB_TAP_GESTURE_TRIPLE = 3,
} tb_tap_gesture_t;
static inline bool tb_tap_gesture_valid(uint32_t v)
{ switch (v) { case 1: case 2: case 3: return true; default: return false; } }

typedef enum {
    TB_TAP_SIDE_UNKNOWN = 0,
    TB_TAP_SIDE_FACE = 1,
    TB_TAP_SIDE_EDGE = 2,
} tb_tap_side_t;
static inline bool tb_tap_side_valid(uint32_t v)
{ switch (v) { case 0: case 1: case 2: return true; default: return false; } }

typedef enum {
    TB_HANDEDNESS_RIGHT = 0,
    TB_HANDEDNESS_LEFT = 1,
} tb_handedness_t;
static inline bool tb_handedness_valid(uint32_t v)
{ switch (v) { case 0: case 1: return true; default: return false; } }

typedef enum {
    TB_PROVENANCE_MEASURED = 0,
    TB_PROVENANCE_FITTED = 1,
    TB_PROVENANCE_ASSUMED = 2,
} tb_provenance_t;
static inline bool tb_provenance_valid(uint32_t v)
{ switch (v) { case 0: case 1: case 2: return true; default: return false; } }

typedef enum {
    TB_RESET_REASON_UNKNOWN = 0,
    TB_RESET_REASON_POWER_ON = 1,
    TB_RESET_REASON_EXTERNAL = 2,
    TB_RESET_REASON_SOFTWARE = 3,
    TB_RESET_REASON_PANIC = 4,
    TB_RESET_REASON_INT_WATCHDOG = 5,
    TB_RESET_REASON_TASK_WATCHDOG = 6,
    TB_RESET_REASON_OTHER_WATCHDOG = 7,
    TB_RESET_REASON_DEEP_SLEEP = 8,
    TB_RESET_REASON_BROWNOUT = 9,
} tb_reset_reason_t;
static inline bool tb_reset_reason_valid(uint32_t v)
{ switch (v) { case 0: case 1: case 2: case 3: case 4: case 5: case 6: case 7: case 8: case 9: return true; default: return false; } }

typedef enum {
    TB_COMMAND_RESULT_OK = 0,
    TB_COMMAND_RESULT_BAD_VERSION = 1,
    TB_COMMAND_RESULT_OUT_OF_RANGE = 2,
    TB_COMMAND_RESULT_BUSY = 3,
    TB_COMMAND_RESULT_UNKNOWN_SHOT = 4,
    TB_COMMAND_RESULT_INVALID_STATE = 5,
    TB_COMMAND_RESULT_STORAGE_ERROR = 6,
} tb_command_result_t;
static inline bool tb_command_result_valid(uint32_t v)
{ switch (v) { case 0: case 1: case 2: case 3: case 4: case 5: case 6: return true; default: return false; } }

typedef struct {
    int16_t ax;  /* m/s2, scale in accel_scale */
    int16_t ay;  /* m/s2, scale in accel_scale */
    int16_t az;  /* m/s2, scale in accel_scale */
    int16_t gx;  /* rad/s, scale in gyro_scale */
    int16_t gy;  /* rad/s, scale in gyro_scale */
    int16_t gz;  /* rad/s, scale in gyro_scale */
    int16_t hx;  /* m/s2, scale in highg_scale */
    int16_t hy;  /* m/s2, scale in highg_scale */
    int16_t hz;  /* m/s2, scale in highg_scale */
} tb_sample9_t;
/* m/s2 */
static inline float tb_sample9_ax_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->ax * scale_per_count; }
int tb_sample9_ax_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* m/s2 */
static inline float tb_sample9_ay_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->ay * scale_per_count; }
int tb_sample9_ay_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* m/s2 */
static inline float tb_sample9_az_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->az * scale_per_count; }
int tb_sample9_az_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* rad/s */
static inline float tb_sample9_gx_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->gx * scale_per_count; }
int tb_sample9_gx_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* rad/s */
static inline float tb_sample9_gy_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->gy * scale_per_count; }
int tb_sample9_gy_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* rad/s */
static inline float tb_sample9_gz_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->gz * scale_per_count; }
int tb_sample9_gz_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* m/s2 */
static inline float tb_sample9_hx_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->hx * scale_per_count; }
int tb_sample9_hx_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* m/s2 */
static inline float tb_sample9_hy_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->hy * scale_per_count; }
int tb_sample9_hy_set_si(tb_sample9_t *m, float scale_per_count, float value);
/* m/s2 */
static inline float tb_sample9_hz_si(const tb_sample9_t *m, float scale_per_count)
{ return (float)m->hz * scale_per_count; }
int tb_sample9_hz_set_si(tb_sample9_t *m, float scale_per_count, float value);

/* ShotSummary (characteristic 'shots'). Sent first for every hit; the window follows as WindowChunks. Resent until AckShot. */
#define TB_MSG_SHOT_SUMMARY 0x01
#define TB_SHOT_SUMMARY_MAX_SIZE 57u
typedef enum { TB_SHOT_SUMMARY_TIME_BOOT_RELATIVE = 0, TB_SHOT_SUMMARY_TIME_WALL_CLOCK = 1 } tb_shot_summary_time_tag_t;
typedef struct {
    uint32_t uptime_ms;  /* ms, x1 per count */
} tb_shot_summary_time_boot_relative_t;
typedef struct {
    uint64_t unix_ms;  /* ms, x1 per count */
} tb_shot_summary_time_wall_clock_t;
typedef struct {
    tb_shot_summary_time_tag_t tag;
    union {
        tb_shot_summary_time_boot_relative_t boot_relative;
        tb_shot_summary_time_wall_clock_t wall_clock;
    } as;
} tb_shot_summary_time_t;

typedef enum { TB_SHOT_SUMMARY_ANALYSIS_NOT_AVAILABLE = 0, TB_SHOT_SUMMARY_ANALYSIS_AVAILABLE = 1 } tb_shot_summary_analysis_tag_t;
typedef struct {
    tb_stroke_type_t stroke;
    tb_spin_type_t spin_type;
    int16_t swing_speed;  /* m/s, x0.01 per count */
    int16_t ball_speed;  /* m/s, x0.01 per count, ESTIMATE */
    int16_t ball_spin;  /* rad/s, x0.1 per count, ESTIMATE */
    int16_t face_angle;  /* rad, x0.0001 per count */
    int16_t swing_path;  /* rad, x0.0001 per count */
    int16_t impact_along;  /* m, x0.0001 per count, ESTIMATE */
    int16_t impact_across;  /* m, x0.0001 per count, ESTIMATE */
} tb_shot_summary_analysis_available_t;
typedef struct {
    tb_shot_summary_analysis_tag_t tag;
    union {
        tb_shot_summary_analysis_available_t available;
    } as;
} tb_shot_summary_analysis_t;

typedef enum { TB_SHOT_SUMMARY_SWEET_NOT_AVAILABLE = 0, TB_SHOT_SUMMARY_SWEET_AVAILABLE = 1 } tb_shot_summary_sweet_tag_t;
typedef struct {
    bool is_sweet;
    uint8_t toward_frame;  /* percent, x1 per count */
    int16_t loudness;  /* dBFS, x0.01 per count */
} tb_shot_summary_sweet_available_t;
typedef struct {
    tb_shot_summary_sweet_tag_t tag;
    union {
        tb_shot_summary_sweet_available_t available;
    } as;
} tb_shot_summary_sweet_t;

typedef struct {
    uint32_t shot_id;
    tb_shot_summary_time_t time;
    tb_detector_t detector;
    tb_shot_summary_analysis_t analysis;
    bool accel_saturated;
    bool gyro_saturated;
    bool highg_saturated;
    bool mic_clipped;
    tb_shot_summary_sweet_t sweet;
    uint16_t sample_rate;  /* Hz, x1 per count */
    uint16_t window_samples;
    uint16_t impact_index;
    uint8_t window_chunks;
    bool window_gap;
    uint32_t config_crc;
    uint32_t compute_us;  /* us, x1 per count */
} tb_shot_summary_t;
int tb_shot_summary_encode(const tb_shot_summary_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_shot_summary_decode(tb_shot_summary_t *m, const uint8_t *buf, size_t len);
/* m/s */
static inline float tb_shot_summary_analysis_available_swing_speed_si(const tb_shot_summary_t *m)
{ return (float)m->analysis.as.available.swing_speed * 0.01f; }
int tb_shot_summary_analysis_available_swing_speed_set_si(tb_shot_summary_t *m, float value);
/* m/s, ESTIMATE */
static inline float tb_shot_summary_analysis_available_ball_speed_si(const tb_shot_summary_t *m)
{ return (float)m->analysis.as.available.ball_speed * 0.01f; }
int tb_shot_summary_analysis_available_ball_speed_set_si(tb_shot_summary_t *m, float value);
/* rad/s, ESTIMATE */
static inline float tb_shot_summary_analysis_available_ball_spin_si(const tb_shot_summary_t *m)
{ return (float)m->analysis.as.available.ball_spin * 0.1f; }
int tb_shot_summary_analysis_available_ball_spin_set_si(tb_shot_summary_t *m, float value);
/* rad */
static inline float tb_shot_summary_analysis_available_face_angle_si(const tb_shot_summary_t *m)
{ return (float)m->analysis.as.available.face_angle * 0.0001f; }
int tb_shot_summary_analysis_available_face_angle_set_si(tb_shot_summary_t *m, float value);
/* rad */
static inline float tb_shot_summary_analysis_available_swing_path_si(const tb_shot_summary_t *m)
{ return (float)m->analysis.as.available.swing_path * 0.0001f; }
int tb_shot_summary_analysis_available_swing_path_set_si(tb_shot_summary_t *m, float value);
/* m, ESTIMATE */
static inline float tb_shot_summary_analysis_available_impact_along_si(const tb_shot_summary_t *m)
{ return (float)m->analysis.as.available.impact_along * 0.0001f; }
int tb_shot_summary_analysis_available_impact_along_set_si(tb_shot_summary_t *m, float value);
/* m, ESTIMATE */
static inline float tb_shot_summary_analysis_available_impact_across_si(const tb_shot_summary_t *m)
{ return (float)m->analysis.as.available.impact_across * 0.0001f; }
int tb_shot_summary_analysis_available_impact_across_set_si(tb_shot_summary_t *m, float value);
/* dBFS */
static inline float tb_shot_summary_sweet_available_loudness_si(const tb_shot_summary_t *m)
{ return (float)m->sweet.as.available.loudness * 0.01f; }
int tb_shot_summary_sweet_available_loudness_set_si(tb_shot_summary_t *m, float value);

/* WindowChunk (characteristic 'shots'). Part of a shot's 448-sample window. Every chunk states its own scales. */
#define TB_MSG_WINDOW_CHUNK 0x02
#define TB_WINDOW_CHUNK_MAX_SIZE 165u
typedef struct {
    uint32_t shot_id;
    uint8_t index;
    uint16_t first_sample;
    float accel_scale;  /* m/s2/count */
    float gyro_scale;  /* rad/s/count */
    float highg_scale;  /* m/s2/count */
    uint8_t samples_count;
    tb_sample9_t samples[8];
} tb_window_chunk_t;
int tb_window_chunk_encode(const tb_window_chunk_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_window_chunk_decode(tb_window_chunk_t *m, const uint8_t *buf, size_t len);

/* RawBlock (characteristic 'shots'). Debug mode only (raw_debug). Up to 8 consecutive samples starting at the running sample index first_sample, in raw counts with their scales. Blocks are not in time order: after each shot the racket sends the samples nearest the impact first, alternating before and after, then outward until the next shot (middle out). Best effort, never acknowledged or resent. gaps_total counts the samples the racket wanted to send but did not, since boot. */
#define TB_MSG_RAW_BLOCK 0x03
#define TB_RAW_BLOCK_MAX_SIZE 170u
typedef struct {
    uint32_t seq;
    uint32_t first_sample;
    uint32_t gaps_total;
    float accel_scale;  /* m/s2/count */
    float gyro_scale;  /* rad/s/count */
    float highg_scale;  /* m/s2/count */
    uint8_t samples_count;
    tb_sample9_t samples[8];
} tb_raw_block_t;
int tb_raw_block_encode(const tb_raw_block_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_raw_block_decode(tb_raw_block_t *m, const uint8_t *buf, size_t len);

/* TapEvent (characteristic 'shots'). */
#define TB_MSG_TAP_EVENT 0x04
#define TB_TAP_EVENT_MAX_SIZE 11u
typedef struct {
    uint32_t tap_id;
    tb_tap_gesture_t gesture;
    tb_tap_side_t side;
    uint32_t uptime_ms;  /* ms, x1 per count */
} tb_tap_event_t;
int tb_tap_event_encode(const tb_tap_event_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_tap_event_decode(tb_tap_event_t *m, const uint8_t *buf, size_t len);

/* Pose (characteristic 'pose'). Racket orientation (racket frame relative to a gravity-aligned world frame). */
#define TB_MSG_POSE 0x10
#define TB_POSE_MAX_SIZE 15u
typedef struct {
    uint16_t seq;
    uint32_t uptime_ms;  /* ms, x1 per count */
    int16_t q[4];  /* ratio, x3.05185e-05 per count */
} tb_pose_t;
int tb_pose_encode(const tb_pose_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_pose_decode(tb_pose_t *m, const uint8_t *buf, size_t len);
/* ratio */
static inline float tb_pose_q_si(const tb_pose_t *m, size_t i)
{ return (float)m->q[i] * 3.051850947599719e-05f; }
int tb_pose_q_set_si(tb_pose_t *m, size_t i, float value);

/* Status (characteristic 'status'). */
#define TB_MSG_STATUS 0x20
#define TB_STATUS_MAX_SIZE 66u
typedef enum { TB_STATUS_BATTERY_NOT_FITTED = 0, TB_STATUS_BATTERY_FITTED = 1 } tb_status_battery_tag_t;
typedef struct {
    uint16_t voltage;  /* V, x0.001 per count */
} tb_status_battery_fitted_t;
typedef struct {
    tb_status_battery_tag_t tag;
    union {
        tb_status_battery_fitted_t fitted;
    } as;
} tb_status_battery_t;

typedef struct {
    uint8_t fw_major;
    uint8_t fw_minor;
    uint8_t fw_patch;
    uint8_t protocol_major;
    uint8_t protocol_minor;
    uint32_t core_version;
    tb_mode_t mode;
    tb_reset_reason_t reset_reason;
    uint32_t uptime_ms;  /* ms, x1 per count */
    bool time_set;
    tb_status_battery_t battery;
    bool imu_ok;
    uint16_t imu_reinit_count;
    bool mic_ok;
    float accel_full_scale;  /* m/s2 */
    float gyro_full_scale;  /* rad/s */
    float highg_full_scale;  /* m/s2 */
    uint32_t sample_gap_count;
    uint32_t fifo_overrun_count;
    uint16_t worst_fifo_latency_us;  /* us, x1 per count */
    uint8_t backlog_ram;
    uint16_t backlog_flash;
    uint32_t backlog_dropped;
    uint16_t backlog_crc_errors;
    uint32_t last_compute_us;  /* us, x1 per count */
    uint8_t ble_queue_depth;
    uint8_t ble_queue_max;
    uint32_t config_crc;
    bool crash_log_available;
} tb_status_t;
int tb_status_encode(const tb_status_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_status_decode(tb_status_t *m, const uint8_t *buf, size_t len);
/* V */
static inline float tb_status_battery_fitted_voltage_si(const tb_status_t *m)
{ return (float)m->battery.as.fitted.voltage * 0.001f; }
int tb_status_battery_fitted_voltage_set_si(tb_status_t *m, float value);

/* CommandResponse (characteristic 'status'). */
#define TB_MSG_COMMAND_RESPONSE 0x21
#define TB_COMMAND_RESPONSE_MAX_SIZE 4u
typedef struct {
    uint8_t seq;
    uint8_t command_id;
    tb_command_result_t result;
} tb_command_response_t;
int tb_command_response_encode(const tb_command_response_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_command_response_decode(tb_command_response_t *m, const uint8_t *buf, size_t len);

/* CrashLog (characteristic 'status'). */
#define TB_MSG_CRASH_LOG 0x22
#define TB_CRASH_LOG_MAX_SIZE 31u
typedef enum { TB_CRASH_LOG_ENTRY_EMPTY = 0, TB_CRASH_LOG_ENTRY_RECORD = 1 } tb_crash_log_entry_tag_t;
typedef struct {
    tb_reset_reason_t reason;
    uint8_t task_name[16];
    uint32_t pc;
    uint32_t uptime_ms;  /* ms, x1 per count */
    uint32_t boot_count;
} tb_crash_log_entry_record_t;
typedef struct {
    tb_crash_log_entry_tag_t tag;
    union {
        tb_crash_log_entry_record_t record;
    } as;
} tb_crash_log_entry_t;

typedef struct {
    tb_crash_log_entry_t entry;
} tb_crash_log_t;
int tb_crash_log_encode(const tb_crash_log_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_crash_log_decode(tb_crash_log_t *m, const uint8_t *buf, size_t len);

/* SetTime (characteristic 'control'). */
#define TB_MSG_SET_TIME 0x40
#define TB_SET_TIME_MAX_SIZE 10u
typedef struct {
    uint8_t seq;
    uint64_t unix_ms;  /* ms, x1 per count */
} tb_set_time_t;
int tb_set_time_encode(const tb_set_time_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_set_time_decode(tb_set_time_t *m, const uint8_t *buf, size_t len);

/* SetShotConfig (characteristic 'control'). Calibration + racket profile + handedness. Persisted in NVS by the racket. */
#define TB_MSG_SET_SHOT_CONFIG 0x41
#define TB_SET_SHOT_CONFIG_MAX_SIZE 42u
typedef struct {
    uint8_t seq;
    uint16_t config_version;
    int16_t sensor_to_racket[9];  /* ratio, x3.05185e-05 per count */
    tb_handedness_t handedness;
    uint16_t racket_length;  /* m, x0.0001 per count */
    uint16_t sweet_spot_distance;  /* m, x0.0001 per count */
    uint16_t swing_radius;  /* m, x0.0001 per count */
    tb_provenance_t swing_radius_provenance;
    int16_t gyro_bias[3];  /* rad/s, x0.0001 per count */
    int16_t accel_bias[3];  /* m/s2, x0.001 per count */
} tb_set_shot_config_t;
int tb_set_shot_config_encode(const tb_set_shot_config_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_set_shot_config_decode(tb_set_shot_config_t *m, const uint8_t *buf, size_t len);
/* ratio */
static inline float tb_set_shot_config_sensor_to_racket_si(const tb_set_shot_config_t *m, size_t i)
{ return (float)m->sensor_to_racket[i] * 3.051850947599719e-05f; }
int tb_set_shot_config_sensor_to_racket_set_si(tb_set_shot_config_t *m, size_t i, float value);
/* m */
static inline float tb_set_shot_config_racket_length_si(const tb_set_shot_config_t *m)
{ return (float)m->racket_length * 0.0001f; }
int tb_set_shot_config_racket_length_set_si(tb_set_shot_config_t *m, float value);
/* m */
static inline float tb_set_shot_config_sweet_spot_distance_si(const tb_set_shot_config_t *m)
{ return (float)m->sweet_spot_distance * 0.0001f; }
int tb_set_shot_config_sweet_spot_distance_set_si(tb_set_shot_config_t *m, float value);
/* m */
static inline float tb_set_shot_config_swing_radius_si(const tb_set_shot_config_t *m)
{ return (float)m->swing_radius * 0.0001f; }
int tb_set_shot_config_swing_radius_set_si(tb_set_shot_config_t *m, float value);
/* rad/s */
static inline float tb_set_shot_config_gyro_bias_si(const tb_set_shot_config_t *m, size_t i)
{ return (float)m->gyro_bias[i] * 0.0001f; }
int tb_set_shot_config_gyro_bias_set_si(tb_set_shot_config_t *m, size_t i, float value);
/* m/s2 */
static inline float tb_set_shot_config_accel_bias_si(const tb_set_shot_config_t *m, size_t i)
{ return (float)m->accel_bias[i] * 0.001f; }
int tb_set_shot_config_accel_bias_set_si(tb_set_shot_config_t *m, size_t i, float value);

/* SetMode (characteristic 'control'). */
#define TB_MSG_SET_MODE 0x42
#define TB_SET_MODE_MAX_SIZE 3u
typedef struct {
    uint8_t seq;
    tb_mode_t mode;
} tb_set_mode_t;
int tb_set_mode_encode(const tb_set_mode_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_set_mode_decode(tb_set_mode_t *m, const uint8_t *buf, size_t len);

/* AckShot (characteristic 'control'). */
#define TB_MSG_ACK_SHOT 0x43
#define TB_ACK_SHOT_MAX_SIZE 6u
typedef struct {
    uint8_t seq;
    uint32_t shot_id;
} tb_ack_shot_t;
int tb_ack_shot_encode(const tb_ack_shot_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_ack_shot_decode(tb_ack_shot_t *m, const uint8_t *buf, size_t len);

/* RequestChunks (characteristic 'control'). */
#define TB_MSG_REQUEST_CHUNKS 0x44
#define TB_REQUEST_CHUNKS_MAX_SIZE 63u
typedef struct {
    uint8_t seq;
    uint32_t shot_id;
    uint8_t chunks_count;
    uint8_t chunks[56];
} tb_request_chunks_t;
int tb_request_chunks_encode(const tb_request_chunks_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_request_chunks_decode(tb_request_chunks_t *m, const uint8_t *buf, size_t len);

/* ReadCrashLog (characteristic 'control'). */
#define TB_MSG_READ_CRASH_LOG 0x45
#define TB_READ_CRASH_LOG_MAX_SIZE 2u
typedef struct {
    uint8_t seq;
} tb_read_crash_log_t;
int tb_read_crash_log_encode(const tb_read_crash_log_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_read_crash_log_decode(tb_read_crash_log_t *m, const uint8_t *buf, size_t len);

/* Reboot (characteristic 'control'). */
#define TB_MSG_REBOOT 0x46
#define TB_REBOOT_MAX_SIZE 2u
typedef struct {
    uint8_t seq;
} tb_reboot_t;
int tb_reboot_encode(const tb_reboot_t *m, uint8_t *buf, size_t cap, size_t *out_len);
int tb_reboot_decode(tb_reboot_t *m, const uint8_t *buf, size_t len);

/* GATT (racket = peripheral). UUID128 lists are little-endian bytes, e.g. for BLE_UUID128_INIT(). */
#define TB_GATT_SERVICE_UUID "a7503876-9822-4da8-b39f-9abfe1fa3502"
#define TB_GATT_SERVICE_UUID128 0x02, 0x35, 0xfa, 0xe1, 0xbf, 0x9a, 0x9f, 0xb3, 0xa8, 0x4d, 0x22, 0x98, 0x76, 0x38, 0x50, 0xa7
#define TB_GATT_PROP_READ 0x01u
#define TB_GATT_PROP_WRITE 0x02u
#define TB_GATT_PROP_NOTIFY 0x04u
#define TB_GATT_SHOTS_UUID "a50ea15c-351b-43ad-a3ae-45ff01ac1699"
#define TB_GATT_SHOTS_UUID128 0x99, 0x16, 0xac, 0x01, 0xff, 0x45, 0xae, 0xa3, 0xad, 0x43, 0x1b, 0x35, 0x5c, 0xa1, 0x0e, 0xa5
#define TB_GATT_SHOTS_PROPS (TB_GATT_PROP_NOTIFY)
#define TB_GATT_CONTROL_UUID "7d811be2-8a37-45a0-8ca0-d0434a32da72"
#define TB_GATT_CONTROL_UUID128 0x72, 0xda, 0x32, 0x4a, 0x43, 0xd0, 0xa0, 0x8c, 0xa0, 0x45, 0x37, 0x8a, 0xe2, 0x1b, 0x81, 0x7d
#define TB_GATT_CONTROL_PROPS (TB_GATT_PROP_WRITE)
#define TB_GATT_STATUS_UUID "885db0be-c723-48e2-a5ca-26f631423129"
#define TB_GATT_STATUS_UUID128 0x29, 0x31, 0x42, 0x31, 0xf6, 0x26, 0xca, 0xa5, 0xe2, 0x48, 0x23, 0xc7, 0xbe, 0xb0, 0x5d, 0x88
#define TB_GATT_STATUS_PROPS (TB_GATT_PROP_READ | TB_GATT_PROP_NOTIFY)
#define TB_GATT_POSE_UUID "a58cc18d-bd56-4f8d-b2e4-1ad3bfd0fda0"
#define TB_GATT_POSE_UUID128 0xa0, 0xfd, 0xd0, 0xbf, 0xd3, 0x1a, 0xe4, 0xb2, 0x8d, 0x4f, 0x56, 0xbd, 0x8d, 0xc1, 0x8c, 0xa5
#define TB_GATT_POSE_PROPS (TB_GATT_PROP_NOTIFY)
typedef enum {
    TB_CHAR_SHOTS = 0,
    TB_CHAR_CONTROL = 1,
    TB_CHAR_STATUS = 2,
    TB_CHAR_POSE = 3,
    TB_CHAR_COUNT = 4
} tb_char_t;
/* The characteristic a message id travels on; TB_CHAR_COUNT for an unknown id. */
static inline tb_char_t tb_msg_characteristic(uint8_t id)
{
    switch (id) {
    case 0x01: return TB_CHAR_SHOTS;
    case 0x02: return TB_CHAR_SHOTS;
    case 0x03: return TB_CHAR_SHOTS;
    case 0x04: return TB_CHAR_SHOTS;
    case 0x10: return TB_CHAR_POSE;
    case 0x20: return TB_CHAR_STATUS;
    case 0x21: return TB_CHAR_STATUS;
    case 0x22: return TB_CHAR_STATUS;
    case 0x40: return TB_CHAR_CONTROL;
    case 0x41: return TB_CHAR_CONTROL;
    case 0x42: return TB_CHAR_CONTROL;
    case 0x43: return TB_CHAR_CONTROL;
    case 0x44: return TB_CHAR_CONTROL;
    case 0x45: return TB_CHAR_CONTROL;
    case 0x46: return TB_CHAR_CONTROL;
    default: return TB_CHAR_COUNT;
    }
}

/* P-8: TB_OK when the peer's status reports our protocol major, else TB_ERR_VERSION. */
static inline int tb_check_compatible(const tb_status_t *peer)
{ return peer->protocol_major == TB_PROTO_MAJOR ? TB_OK : TB_ERR_VERSION; }

#endif /* TB_PROTO_H */
