#include "ringbuf.h"

#include <string.h>

bool ringbuf_init(ringbuf_t *rb, void *storage, size_t elem_size, uint32_t capacity)
{
    if (rb == NULL || storage == NULL || elem_size == 0 || capacity < 2 || (capacity & (capacity - 1u)) != 0) {
        return false;
    }
    rb->buf = storage;
    rb->elem_size = elem_size;
    rb->mask = capacity - 1u;
    atomic_init(&rb->head, 0);
    atomic_init(&rb->tail, 0);
    atomic_init(&rb->dropped, 0);
    return true;
}

bool ringbuf_push(ringbuf_t *rb, const void *elem)
{
    const uint32_t head = (uint32_t)atomic_load_explicit(&rb->head, memory_order_relaxed);
    const uint32_t tail = (uint32_t)atomic_load_explicit(&rb->tail, memory_order_acquire);
    if (head - tail > rb->mask) { /* full: capacity elements in flight */
        atomic_fetch_add_explicit(&rb->dropped, 1, memory_order_relaxed);
        return false;
    }
    memcpy(rb->buf + (size_t)(head & rb->mask) * rb->elem_size, elem, rb->elem_size);
    /* release: the element bytes are visible before the consumer can see the new head */
    atomic_store_explicit(&rb->head, head + 1u, memory_order_release);
    return true;
}

bool ringbuf_pop(ringbuf_t *rb, void *out)
{
    const uint32_t tail = (uint32_t)atomic_load_explicit(&rb->tail, memory_order_relaxed);
    const uint32_t head = (uint32_t)atomic_load_explicit(&rb->head, memory_order_acquire);
    if (head == tail) {
        return false;
    }
    memcpy(out, rb->buf + (size_t)(tail & rb->mask) * rb->elem_size, rb->elem_size);
    /* release: the copy is finished before the producer may reuse the slot */
    atomic_store_explicit(&rb->tail, tail + 1u, memory_order_release);
    return true;
}

uint32_t ringbuf_count(ringbuf_t *rb)
{
    const uint32_t head = (uint32_t)atomic_load_explicit(&rb->head, memory_order_acquire);
    const uint32_t tail = (uint32_t)atomic_load_explicit(&rb->tail, memory_order_acquire);
    return head - tail;
}

uint32_t ringbuf_capacity(const ringbuf_t *rb)
{
    return rb->mask + 1u;
}

uint32_t ringbuf_dropped(ringbuf_t *rb)
{
    return (uint32_t)atomic_load_explicit(&rb->dropped, memory_order_relaxed);
}
