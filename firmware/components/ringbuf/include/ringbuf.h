/* Lock-free single-producer / single-consumer ring of fixed-size elements (FW-8, FW-33).
 * Used between the sampling task (producer) and the pipeline task (consumer). C11 atomics with acquire/release
 * ordering; no locks, no volatile flags, no heap (the caller supplies storage).
 * Exactly one task may call ringbuf_push and exactly one task may call ringbuf_pop. */
#ifndef RINGBUF_H
#define RINGBUF_H

#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    uint8_t *buf;
    size_t elem_size;
    uint32_t mask;          /* capacity - 1; capacity is a power of two */
    atomic_uint_fast32_t head;    /* next slot to write; only the producer stores it */
    atomic_uint_fast32_t tail;    /* next slot to read; only the consumer stores it */
    atomic_uint_fast32_t dropped; /* pushes refused because the ring was full (reported in Status) */
} ringbuf_t;

/* storage must hold capacity * elem_size bytes; capacity must be a power of two >= 2. */
bool ringbuf_init(ringbuf_t *rb, void *storage, size_t elem_size, uint32_t capacity);

/* Producer only. Copies *elem in; when full, drops it, counts it and returns false (the newest sample is lost,
 * the consumer sees the gap through the sample index). */
bool ringbuf_push(ringbuf_t *rb, const void *elem);

/* Consumer only. Copies the oldest element to *out; returns false when empty. */
bool ringbuf_pop(ringbuf_t *rb, void *out);

uint32_t ringbuf_count(ringbuf_t *rb);
uint32_t ringbuf_capacity(const ringbuf_t *rb);
uint32_t ringbuf_dropped(ringbuf_t *rb);

#endif /* RINGBUF_H */
