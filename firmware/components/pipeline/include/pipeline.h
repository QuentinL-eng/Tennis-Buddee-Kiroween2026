/* The firmware pipeline task body (FW-10, FW-11, FW-35): sampling ring -> rk_pipeline -> typed events.
 * It owns no algorithm: every decision is rk_pipeline_feed() from core/, the same call the fixture replays make,
 * so the racket's events equal the golden replay logs by construction (tested by test_pipeline on every fixture).
 *
 * Data flow (structure.md: pipeline depends on core + ring buffer, talks to others only through queues):
 *   ringbuf of pipe_sample_t  --pipe_step-->  evq of pipe_event_t
 *                                             + window slots, handed out by slot id through a free-slot queue
 * A finished window is packed to int16 counts (rk_window_pack) into a free slot; the consumer (shot/backlog task)
 * sends the slot id back to `free_slots` when it has stored it. With no free slot the window event still goes out,
 * with slot PIPE_NO_SLOT, and windows_lost counts it: a shot is never silently invented or silently dropped. */
#ifndef PIPELINE_H
#define PIPELINE_H

#include <stdbool.h>
#include <stdint.h>

#include "events.h"
#include "ringbuf.h"
#include "rk/pipeline.h"
#include "rk/shot.h"
#include "sample_ring.h"

#define PIPE_WINDOW_SLOTS 2u
#define PIPE_NO_SLOT 0xFFu

/* One ring element: the sampling task's output (sample_ring.h). */
typedef ring_sample_t pipe_sample_t;

typedef enum {
    PIPE_EV_RESTART, /* orientation (re)started from gravity */
    PIPE_EV_IMPACT,  /* u.impact */
    PIPE_EV_WINDOW,  /* u.window: impact window complete */
    PIPE_EV_DROPPED, /* a gap destroyed the pending window */
    PIPE_EV_POSE,    /* u.q, every pose_every samples (BLE pose stream, FW-14) */
    PIPE_EV_TAP      /* u.tap: a handle tap gesture (FW-12) */
} pipe_ev_kind_t;

typedef struct {
    rk_impact_t impact;   /* the impact this window belongs to */
    uint32_t first_index; /* index of window sample 0 (impact - RK_WINDOW_PRE_SAMPLES, may wrap) */
    uint16_t missing;     /* zero-filled samples */
    uint8_t saturation;   /* RK_SAT_* */
    uint8_t slot;         /* window slot holding the counts, or PIPE_NO_SLOT */
    uint32_t clamped;     /* values clamped to int16 while packing */
    rk_status_t shot_status; /* RK_OK: `shot` holds core's analysis; otherwise the summary says not_available */
    rk_shot_t shot;
} pipe_window_info_t;

typedef struct {
    pipe_ev_kind_t kind;
    uint32_t index; /* sample index the event happened at */
    union {
        rk_impact_t impact;
        pipe_window_info_t window;
        rk_quat_t q;
        rk_tap_event_t tap;
    } u;
} pipe_event_t;

typedef struct {
    int16_t counts[RK_WINDOW_SAMPLES][9]; /* sensor-frame counts at the pipeline scales: ax..az gx..gz hx..hz */
} pipe_window_t;

typedef struct {
    ringbuf_t *in;            /* pipe_sample_t elements */
    evq_t *out;               /* pipe_event_t items */
    evq_t *free_slots;        /* uint8_t slot ids; pipe_init fills it with every slot */
    evq_t *mic_in;            /* optional: uint32_t sample indices of mic triggers (audio task); NULL = no mic */
    pipe_window_t *windows;   /* PIPE_WINDOW_SLOTS entries */
    rk_scales_t scales;       /* sensitivities of the codes read back from the IMU */
    float matrix[9];          /* sensor-to-racket calibration */
    uint32_t pose_every;      /* 0 = no pose events */
    rk_shot_profile_t profile; /* swing radius, handedness, forehand sign (from the shot config) */
} pipe_cfg_t;

typedef struct {
    uint32_t samples;      /* samples fed */
    uint32_t refused;      /* samples rk_pipeline_feed refused (index not increasing) */
    uint32_t events_lost;  /* output queue full */
    uint32_t windows_lost; /* window ready with no free slot */
    uint32_t mic_triggers; /* mic triggers handed to core (confirmed or not) */
    uint32_t taps;         /* tap gestures reported */
} pipe_stats_t;

typedef struct {
    pipe_cfg_t cfg;
    rk_pipeline_t core;
    rk_impact_t last_impact;
    pipe_stats_t stats;
} pipe_t;

/* False if the config is incomplete, a scale is not a positive number, or core refuses the matrix.
 * Fills `free_slots` (which must be empty, depth >= PIPE_WINDOW_SLOTS) with every slot id. */
bool pipe_init(pipe_t *p, const pipe_cfg_t *cfg);

/* Start the core pipeline over (fresh orientation, detector and history) with new scales, after the IMU was
 * reconfigured. Queues, window slots and stats are kept. The ring should be drained first. */
bool pipe_restart(pipe_t *p, const rk_scales_t *scales);

/* Hand every waiting mic trigger to core (rk_pipeline_mic), then drain up to `max_samples` from the ring; never
 * blocks. Mic triggers usually arrive a few ms late; core confirms them against a jump up to
 * RK_MIC_CONFIRM_SAMPLES either side. Returns how many samples were processed. */
uint32_t pipe_step(pipe_t *p, uint32_t max_samples);

pipe_stats_t pipe_stats(const pipe_t *p);

#endif /* PIPELINE_H */
