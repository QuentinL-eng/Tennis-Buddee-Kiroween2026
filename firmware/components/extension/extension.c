/* Middle-out sample extension. See extension.h. */
#include "extension.h"

#include <string.h>

/* ---- store ------------------------------------------------------------------------------------------------- */

bool ext_store_init(ext_store_t *s, ext_slot_t *storage, uint32_t capacity)
{
    if (s == NULL || storage == NULL || capacity < 16u || (capacity & (capacity - 1u)) != 0u) return false;
    s->slots = storage;
    s->mask = capacity - 1u;
    atomic_init(&s->next, 0u);
    atomic_init(&s->any, 0u);
    for (uint32_t i = 0; i < capacity; i++) {
        atomic_init(&storage[i].idx, EXT_EMPTY);
        for (int k = 0; k < 9; k++) atomic_init(&storage[i].c[k], 0u);
    }
    return true;
}

void ext_store_push(ext_store_t *s, uint32_t index, const int16_t counts[9])
{
    ext_slot_t *sl = &s->slots[index & s->mask];
    /* a reader that began before this write sees the index change and throws its copy away */
    atomic_store_explicit(&sl->idx, EXT_EMPTY, memory_order_relaxed);
    atomic_thread_fence(memory_order_release);
    for (int k = 0; k < 9; k++) atomic_store_explicit(&sl->c[k], (uint16_t)counts[k], memory_order_relaxed);
    atomic_store_explicit(&sl->idx, index, memory_order_release);
    atomic_store_explicit(&s->next, index + 1u, memory_order_release);
    atomic_store_explicit(&s->any, 1u, memory_order_release);
}

bool ext_store_get(const ext_store_t *s, uint32_t index, int16_t out[9])
{
    if (index == EXT_EMPTY) return false;
    const ext_slot_t *sl = &s->slots[index & s->mask];
    if (atomic_load_explicit(&sl->idx, memory_order_acquire) != index) return false;
    for (int k = 0; k < 9; k++) out[k] = (int16_t)(uint16_t)atomic_load_explicit(&sl->c[k], memory_order_relaxed);
    atomic_thread_fence(memory_order_acquire);
    return atomic_load_explicit(&sl->idx, memory_order_relaxed) == index;
}

bool ext_store_newest(const ext_store_t *s, uint32_t *index)
{
    if (atomic_load_explicit(&s->any, memory_order_acquire) == 0u) return false;
    *index = (uint32_t)atomic_load_explicit(&s->next, memory_order_acquire) - 1u;
    return true;
}

uint32_t ext_store_capacity(const ext_store_t *s)
{
    return s->mask + 1u;
}

/* ---- scheduler --------------------------------------------------------------------------------------------- */

/* The slot of `index` may already be (or be being) overwritten by the sample `capacity` later. Two samples of margin. */
static bool expired(const ext_store_t *s, uint32_t newest, uint32_t index)
{
    return index <= newest && (newest - index) + 2u >= ext_store_capacity(s);
}

/* lowest index that is certainly still in the store when the newest is `newest` */
static int64_t reach_floor(const ext_store_t *s, uint32_t newest)
{
    const int64_t lo = (int64_t)newest + 3 - (int64_t)ext_store_capacity(s);
    return lo > 0 ? lo : 0;
}

void ext_sched_init(ext_sched_t *e)
{
    memset(e, 0, sizeof *e);
}

void ext_sched_stop(ext_sched_t *e, const ext_store_t *s)
{
    if (!e->active) return;
    if (!e->back_done && e->back >= e->lo) e->abandoned += (uint32_t)(e->back - e->lo + 1);
    uint32_t newest;
    if (!e->fwd_done && ext_store_newest(s, &newest)) {
        const uint32_t last = newest < e->fwd_end ? newest : e->fwd_end;
        if (last >= e->fwd) e->abandoned += last - e->fwd + 1u; /* counted even if the next window carries them */
    }
    e->active = false;
    e->pending = false;
}

void ext_sched_start(ext_sched_t *e, const ext_store_t *s, uint32_t impact_index)
{
    ext_sched_stop(e, s);
    uint32_t newest = impact_index;
    (void)ext_store_newest(s, &newest);
    e->active = true;
    e->pending = false;
    e->shots++;
    e->turn_back = true;
    e->back = (int64_t)impact_index - (int64_t)RK_WINDOW_PRE_SAMPLES - 1;
    e->lo = reach_floor(s, newest);
    e->back_done = e->back < e->lo;
    e->fwd = impact_index + (uint32_t)RK_WINDOW_POST_SAMPLES;
    e->fwd_end = impact_index + (uint32_t)RK_EXT_TIME_LIMIT_SAMPLES;
    e->fwd_done = false;
}

static bool peek_back(ext_sched_t *e, const ext_store_t *s, ext_block_t *out)
{
    uint32_t newest;
    if (e->back_done || !ext_store_newest(s, &newest)) return false;
    int16_t run[EXT_BLOCK_SAMPLES][9];
    uint8_t n = 0;
    int64_t top = -1;
    int64_t i = e->back;
    while (i >= e->lo && n < EXT_BLOCK_SAMPLES) {
        if (ext_store_get(s, (uint32_t)i, run[n])) {
            if (n == 0) top = i;
            n++;
        } else if (n > 0) {
            break;                 /* a hole ends the run */
        } else if (expired(s, newest, (uint32_t)i)) {
            e->abandoned += (uint32_t)(i - e->lo + 1); /* this and everything older is gone from the store */
            e->back_done = true;
            return false;
        }                          /* else: a hole before the run, step over it */
        i--;
    }
    if (n == 0) {
        e->back_done = true;
        return false;
    }
    out->n = n;
    out->first_sample = (uint32_t)(top - (int64_t)n + 1);
    for (uint8_t k = 0; k < n; k++) memcpy(out->counts[n - 1u - k], run[k], sizeof run[k]); /* ascending order */
    e->pending = true;
    e->pending_back = true;
    e->pending_n = n;
    e->pending_first = out->first_sample;
    return true;
}

static bool peek_fwd(ext_sched_t *e, const ext_store_t *s, ext_block_t *out)
{
    uint32_t newest;
    if (e->fwd_done || !ext_store_newest(s, &newest)) return false;
    if (e->fwd > e->fwd_end) {
        e->fwd_done = true;
        return false;
    }
    if (expired(s, newest, e->fwd)) { /* the link was too slow: the store overwrote what was wanted */
        const uint32_t to = (uint32_t)reach_floor(s, newest);
        e->abandoned += to - e->fwd;
        e->fwd = to;
    }
    if (e->fwd > newest) return false;
    const uint32_t last = newest < e->fwd_end ? newest : e->fwd_end;
    const uint32_t avail = last - e->fwd + 1u;
    if (avail < EXT_BLOCK_SAMPLES && last != e->fwd_end) return false; /* wait for a whole block */
    const uint32_t want = avail < EXT_BLOCK_SAMPLES ? avail : EXT_BLOCK_SAMPLES;
    uint8_t n = 0;
    uint32_t first = e->fwd;
    for (uint32_t i = e->fwd; i <= last && n < want; i++) {
        if (ext_store_get(s, i, out->counts[n])) {
            if (n == 0) first = i;
            n++;
        } else if (n > 0) {
            break;
        } else {
            e->fwd = i + 1u; /* a hole before the run: step over it for good */
        }
    }
    if (n == 0) return false;
    out->n = n;
    out->first_sample = first;
    e->pending = true;
    e->pending_back = false;
    e->pending_n = n;
    e->pending_first = first;
    return true;
}

bool ext_sched_peek(ext_sched_t *e, const ext_store_t *s, ext_block_t *out)
{
    if (!e->active) return false;
    e->pending = false;
    const bool ok = e->turn_back ? (peek_back(e, s, out) || peek_fwd(e, s, out))
                                 : (peek_fwd(e, s, out) || peek_back(e, s, out));
    if (e->back_done && e->fwd_done) e->active = false;
    return ok;
}

void ext_sched_commit(ext_sched_t *e)
{
    if (!e->pending) return;
    e->pending = false;
    e->blocks_sent++;
    e->samples_sent += e->pending_n;
    if (e->pending_back) {
        e->back = (int64_t)e->pending_first - 1;
        if (e->back < e->lo) e->back_done = true;
    } else {
        e->fwd = e->pending_first + e->pending_n;
        if (e->fwd > e->fwd_end) e->fwd_done = true;
    }
    e->turn_back = !e->pending_back;
    if (e->back_done && e->fwd_done) e->active = false;
}
