/* Middle-out sample extension (capture spec CAP-37, CAP-38): around every shot the racket sends more IMU samples than
 * the acked 448-sample window, nearest to the impact first, alternating one block before and one block after, until
 * the next shot is detected. Then it starts again from the new impact.
 *
 * Two parts, both free of BLE and of the ESP-IDF so they run on the host:
 *   ext_store_t  a ring of the last RK_EXT_STORE_SAMPLES raw int16 samples. One writer (the sampling task), any
 *                reader (the link task). A reader never sees a torn or overwritten sample: a slot is read between
 *                two looks at its index (a seqlock built from C11 atomics, no volatile, no lock).
 *   ext_sched_t  the cursor pair. peek builds the next block without moving anything; commit moves the cursor after
 *                the link queued that block. A full link therefore pauses the extension and loses nothing until the
 *                store overwrites the samples or the next shot replaces the cursors; both are counted.
 *
 * It never touches a shot summary, a window chunk or the backlog: the link task calls it only when those have
 * nothing left to send (CAP-41). Counts are the sensor's own raw counts, so a block carries the same scales as
 * the window. */
#ifndef EXTENSION_H
#define EXTENSION_H

#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>

#include "rk/config.h"

#define EXT_BLOCK_SAMPLES 8u /* what one RawBlock carries (protocol max_count, fits the iPhone's 182-byte payload) */
#define EXT_EMPTY 0xFFFFFFFFu

typedef struct {
    atomic_uint idx;                /* index of the sample held, EXT_EMPTY while being written or never written */
    atomic_uint_least16_t c[9];     /* ax ay az gx gy gz hx hy hz in counts */
} ext_slot_t;

typedef struct {
    ext_slot_t *slots;
    uint32_t mask;
    atomic_uint next;               /* newest index written + 1; 0 = nothing yet */
    atomic_uint any;                /* 1 once something was written */
} ext_store_t;

/* `capacity` must be a power of two >= 16. False if not. All slots start empty. */
bool ext_store_init(ext_store_t *s, ext_slot_t *storage, uint32_t capacity);
/* Sampling task only. */
void ext_store_push(ext_store_t *s, uint32_t index, const int16_t counts[9]);
/* Any task. False if the sample was never written or has been overwritten. */
bool ext_store_get(const ext_store_t *s, uint32_t index, int16_t out[9]);
/* Any task. False before the first sample. */
bool ext_store_newest(const ext_store_t *s, uint32_t *index);
uint32_t ext_store_capacity(const ext_store_t *s);

typedef struct {
    uint32_t first_sample;                 /* running sample index of counts[0]; consecutive after that */
    uint8_t n;                             /* 1..EXT_BLOCK_SAMPLES */
    int16_t counts[EXT_BLOCK_SAMPLES][9];
} ext_block_t;

typedef struct {
    bool active;
    bool turn_back;       /* the side that goes next */
    bool back_done, fwd_done;
    int64_t back;         /* next index going down (inclusive); below `lo` there is nothing wanted */
    int64_t lo;           /* lowest index wanted before the shot: what the store reached when the shot started */
    uint32_t fwd;         /* next index going up */
    uint32_t fwd_end;     /* last index wanted after the shot (time limit) */
    bool pending;         /* a peeked block waits for commit */
    bool pending_back;
    uint8_t pending_n;
    uint32_t pending_first;
    uint32_t abandoned;   /* samples wanted but never sent, since boot (RawBlock.gaps_total) */
    uint32_t blocks_sent, samples_sent, shots;
} ext_sched_t;

void ext_sched_init(ext_sched_t *e);

/* A new shot was detected (impact event): the old extension ends, what it did not send is counted. */
void ext_sched_stop(ext_sched_t *e, const ext_store_t *s);

/* The shot's own summary and window are stored for delivery: start sending around `impact_index`. The window covers
 * [impact - RK_WINDOW_PRE_SAMPLES, impact + RK_WINDOW_POST_SAMPLES); the extension continues outward from there. */
void ext_sched_start(ext_sched_t *e, const ext_store_t *s, uint32_t impact_index);

/* Build the next block (nearest first, sides alternate; a side with nothing sends the turn to the other). False when
 * nothing can be sent now. Does not move the cursors: call ext_sched_commit when the block was queued. A second peek
 * without a commit rebuilds the same block unless the store moved on. */
bool ext_sched_peek(ext_sched_t *e, const ext_store_t *s, ext_block_t *out);
void ext_sched_commit(ext_sched_t *e);

#endif /* EXTENSION_H */
