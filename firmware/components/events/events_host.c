/* Host implementation of events.h (tests only): a bounded FIFO with a mutex and two condition variables. */
#include "events.h"

#include <errno.h>
#include <string.h>
#include <time.h>

bool evq_init(evq_t *q, void *storage, size_t item_size, uint32_t depth)
{
    if (q == NULL || storage == NULL || item_size == 0 || depth == 0) return false;
    q->item_size = item_size;
    q->depth = depth;
    q->high_water = 0;
    q->storage = storage;
    q->head = q->count = 0;
    pthread_mutex_init(&q->mu, NULL);
    pthread_cond_init(&q->not_empty, NULL);
    pthread_cond_init(&q->not_full, NULL);
    return true;
}

/* Wait on `cv` until `ready` holds or timeout_ms passes. Called with the mutex held. */
static bool wait_until(evq_t *q, pthread_cond_t *cv, bool (*ready)(const evq_t *), uint32_t timeout_ms)
{
    if (timeout_ms == EVQ_FOREVER) {
        while (!ready(q)) pthread_cond_wait(cv, &q->mu);
        return true;
    }
    struct timespec deadline;
    clock_gettime(CLOCK_REALTIME, &deadline);
    deadline.tv_sec += (time_t)(timeout_ms / 1000u);
    deadline.tv_nsec += (long)(timeout_ms % 1000u) * 1000000L;
    if (deadline.tv_nsec >= 1000000000L) {
        deadline.tv_sec += 1;
        deadline.tv_nsec -= 1000000000L;
    }
    while (!ready(q)) {
        if (pthread_cond_timedwait(cv, &q->mu, &deadline) == ETIMEDOUT) return ready(q);
    }
    return true;
}

static bool has_space(const evq_t *q) { return q->count < q->depth; }
static bool has_item(const evq_t *q) { return q->count > 0; }

bool evq_send(evq_t *q, const void *item, uint32_t timeout_ms)
{
    pthread_mutex_lock(&q->mu);
    bool ok = wait_until(q, &q->not_full, has_space, timeout_ms);
    if (ok) {
        uint32_t slot = (q->head + q->count) % q->depth;
        memcpy(q->storage + (size_t)slot * q->item_size, item, q->item_size);
        q->count++;
        if (q->count > q->high_water) q->high_water = q->count;
        pthread_cond_signal(&q->not_empty);
    }
    pthread_mutex_unlock(&q->mu);
    return ok;
}

bool evq_receive(evq_t *q, void *out, uint32_t timeout_ms)
{
    pthread_mutex_lock(&q->mu);
    bool ok = wait_until(q, &q->not_empty, has_item, timeout_ms);
    if (ok) {
        memcpy(out, q->storage + (size_t)q->head * q->item_size, q->item_size);
        q->head = (q->head + 1u) % q->depth;
        q->count--;
        pthread_cond_signal(&q->not_full);
    }
    pthread_mutex_unlock(&q->mu);
    return ok;
}

uint32_t evq_count(evq_t *q)
{
    pthread_mutex_lock(&q->mu);
    uint32_t n = q->count;
    pthread_mutex_unlock(&q->mu);
    return n;
}

uint32_t evq_high_water(evq_t *q)
{
    pthread_mutex_lock(&q->mu);
    uint32_t n = q->high_water;
    pthread_mutex_unlock(&q->mu);
    return n;
}
