/* Typed event queues between firmware tasks (FW-33): the only way modules talk to each other.
 * Each queue carries one struct type, fixed at evq_init; senders and receivers pass pointers to that type.
 * Device: FreeRTOS static queues (no heap). Host: mutex + condition variable, so tests can use real threads.
 * Event structs are declared by the module that sends them, in its own header. */
#ifndef EVENTS_H
#define EVENTS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef ESP_PLATFORM
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#else
#include <pthread.h>
#endif

#define EVQ_FOREVER UINT32_MAX

typedef struct {
    size_t item_size;
    uint32_t depth;
    uint32_t high_water; /* deepest the queue has been since init (Status: ble_queue_max and friends) */
#ifdef ESP_PLATFORM
    StaticQueue_t q_state;
    QueueHandle_t q;
#else
    uint8_t *storage;
    uint32_t head, count;
    pthread_mutex_t mu;
    pthread_cond_t not_empty, not_full;
#endif
} evq_t;

/* storage must hold depth * item_size bytes and outlive the queue. */
bool evq_init(evq_t *q, void *storage, size_t item_size, uint32_t depth);

/* Copy *item in, waiting up to timeout_ms for space (0 = do not wait). False on timeout. */
bool evq_send(evq_t *q, const void *item, uint32_t timeout_ms);

/* Copy the oldest item to *out, waiting up to timeout_ms for one. False on timeout. */
bool evq_receive(evq_t *q, void *out, uint32_t timeout_ms);

uint32_t evq_count(evq_t *q);
uint32_t evq_high_water(evq_t *q);

#endif /* EVENTS_H */
