/* Firmware task 2: SPSC ring with a real producer and consumer thread, built with ThreadSanitizer (FW-8, FW-33).
 * The producer retries when full, so every element must arrive exactly once and in order. */
#include <pthread.h>
#include <stdio.h>

#include "ringbuf.h"

#define N 1000000u

typedef struct {
    uint32_t index;
    uint32_t check; /* ~index: catches torn or stale copies */
} elem_t;

static ringbuf_t rb;
static elem_t store[64];

static void *producer(void *arg)
{
    (void)arg;
    for (uint32_t i = 0; i < N; i++) {
        elem_t e = { i, ~i };
        while (!ringbuf_push(&rb, &e)) {
        }
    }
    return NULL;
}

int main(void)
{
    if (!ringbuf_init(&rb, store, sizeof(elem_t), 64)) return 1;
    pthread_t t;
    pthread_create(&t, NULL, producer, NULL);
    uint32_t expect = 0;
    elem_t e;
    while (expect < N) {
        if (ringbuf_pop(&rb, &e)) {
            if (e.index != expect || e.check != ~expect) {
                printf("FAIL: got %u (check %u), expected %u\n", (unsigned)e.index, (unsigned)e.check,
                       (unsigned)expect);
                return 1;
            }
            expect++;
        }
    }
    pthread_join(t, NULL);
    printf("ringbuf threads ok: %u elements in order, %u full retries counted\n", (unsigned)N,
           (unsigned)ringbuf_dropped(&rb));
    return 0;
}
