/* Test-only flat API over the firmware host modules, for the Hypothesis property tests (firmware design: Correctness
 * properties). The real module code runs unchanged; this file only allocates their state and copies values in and
 * out, so cffi needs no struct layouts. This header is the cffi cdef (preprocessed, never copied by hand). */
#ifndef PBT_SHIM_H
#define PBT_SHIM_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* ---- ring buffer of uint32 (ringbuf.c) ---- */
typedef struct pbt_ring pbt_ring;
pbt_ring *pbt_ring_new(uint32_t capacity);
void pbt_ring_free(pbt_ring *r);
bool pbt_ring_push(pbt_ring *r, uint32_t v);
bool pbt_ring_pop(pbt_ring *r, uint32_t *out);
uint32_t pbt_ring_count(pbt_ring *r);
uint32_t pbt_ring_dropped(pbt_ring *r);

/* ---- sampling (sampling.c) into a ring of ring_sample_t, scales 1.0 so SI values equal raw counts ---- */
typedef struct pbt_sampler pbt_sampler;
pbt_sampler *pbt_sampler_new(uint32_t ring_capacity);
void pbt_sampler_free(pbt_sampler *s);
/* `words` holds n FIFO words of 7 bytes: tag, then 6 data bytes */
void pbt_sampler_feed(pbt_sampler *s, const uint8_t *words, size_t n, bool overrun, uint32_t now_index);
/* pop up to max samples: index[k], and the raw ax, gx, hx of each */
size_t pbt_sampler_drain(pbt_sampler *s, uint32_t *index, int32_t *ax, int32_t *gx, int32_t *hx, size_t max);
/* samples, gap_samples, partial, overruns, ring_full, other_words, next_index */
void pbt_sampler_stats(const pbt_sampler *s, uint32_t out[7]);

#endif /* PBT_SHIM_H */
