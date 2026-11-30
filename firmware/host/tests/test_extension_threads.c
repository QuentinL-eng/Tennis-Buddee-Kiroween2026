/* Capture task 2b: the extension store with a real writer thread (the sampling task) and a reader (the link task),
 * built with ThreadSanitizer. A reader must never get a torn sample: whenever ext_store_get says yes, every channel
 * is the value of that index. */
#include <pthread.h>
#include <stdio.h>

#include "extension.h"

#define N 2000000u

static ext_slot_t slots[64]; /* small on purpose: the writer laps the reader all the time */
static ext_store_t store;

static int16_t val(uint32_t index, int c) { return (int16_t)(index * 7u + (uint32_t)c * 1237u); }

static void *writer(void *arg)
{
    (void)arg;
    for (uint32_t i = 0; i < N; i++) {
        int16_t v[9];
        for (int c = 0; c < 9; c++) v[c] = val(i, c);
        ext_store_push(&store, i, v);
    }
    return NULL;
}

int main(void)
{
    if (!ext_store_init(&store, slots, 64)) return 1;
    pthread_t t;
    pthread_create(&t, NULL, writer, NULL);
    uint32_t reads = 0, hits = 0, newest = 0;
    while (!ext_store_newest(&store, &newest) || newest + 1u < N) {
        if (!ext_store_newest(&store, &newest)) continue;
        for (uint32_t back = 0; back < 70u && back <= newest; back++) { /* some within the ring, some already lapped */
            int16_t v[9];
            const uint32_t idx = newest - back;
            reads++;
            if (!ext_store_get(&store, idx, v)) continue;
            hits++;
            for (int c = 0; c < 9; c++) {
                if (v[c] != val(idx, c)) {
                    printf("FAIL: index %u channel %d is %d, expected %d (a torn read)\n", (unsigned)idx, c, v[c],
                           val(idx, c));
                    return 1;
                }
            }
        }
    }
    pthread_join(t, NULL);
    printf("extension store threads ok: %u reads, %u returned a sample, none torn\n", (unsigned)reads,
           (unsigned)hits);
    return 0;
}
