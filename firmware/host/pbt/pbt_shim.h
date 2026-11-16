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
/* `words` holds n FIFO words of 7 bytes: tag, then 6 data bytes; `level` = words in the FIFO before the read */
void pbt_sampler_feed(pbt_sampler *s, const uint8_t *words, size_t n, size_t level, bool overrun,
                      uint32_t now_index);
/* the IMU was re-initialised (sampling_restart) */
void pbt_sampler_restart(pbt_sampler *s);
/* pop up to max samples: index[k], and the raw ax, gx, hx of each */
size_t pbt_sampler_drain(pbt_sampler *s, uint32_t *index, int32_t *ax, int32_t *gx, int32_t *hx, size_t max);
/* samples, gap_samples, partial, overruns, ring_full, other_words, next_index */
void pbt_sampler_stats(const pbt_sampler *s, uint32_t out[7]);

/* ---- a racket for the exactly-once model: backlog.c + link_sm.c over the strict fake flash (storage_fake.c),
 * driven the way main/link_task.c drives them, with a bounded BLE transmit queue ---- */
typedef struct pbt_racket pbt_racket;
pbt_racket *pbt_racket_new(uint32_t flash_slots, uint32_t tx_capacity);
void pbt_racket_free(pbt_racket *r);
/* backlog_put of a packed shot whose summary and window are derived from `seed`. Returns the backlog status. */
int pbt_racket_hit(pbt_racket *r, uint32_t shot_id, uint32_t seed);
/* link up/down; going down also loses every message still in the transmit queue */
void pbt_racket_connect(pbt_racket *r, bool up, uint32_t now_ms);
/* one link-task loop: link_sm_poll, then backlog_service(idle = nothing in flight, link_up) */
void pbt_racket_step(pbt_racket *r, uint32_t now_ms);
int pbt_racket_ack(pbt_racket *r, uint32_t shot_id);
int pbt_racket_request(pbt_racket *r, uint32_t shot_id, const uint8_t *chunks, size_t n);
/* pop the oldest transmitted message into buf; returns its length, 0 when the queue is empty */
size_t pbt_racket_take_tx(pbt_racket *r, uint8_t *buf, size_t cap);
/* the Reboot command: spill RAM to flash as link_task does, then restart (RAM lost, flash kept) */
void pbt_racket_planned_reboot(pbt_racket *r);
/* sudden power loss: `bytes` more bytes reach the flash while the link task keeps working, then the racket restarts */
void pbt_racket_power_cut(pbt_racket *r, uint32_t bytes, uint32_t now_ms);
/* shot ids waiting in RAM, and in flash slots that are complete and pending */
size_t pbt_racket_ram_ids(const pbt_racket *r, uint32_t *out, size_t max);
size_t pbt_racket_flash_ids(const pbt_racket *r, uint32_t *out, size_t max);
/* ram, flash, flash_free, flash_slots, dropped, crc_errors, torn */
void pbt_racket_stats(const pbt_racket *r, uint32_t out[7]);
uint32_t pbt_racket_flash_bytes(const pbt_racket *r);
void pbt_racket_flip_bit(pbt_racket *r, uint32_t byte_offset, uint32_t bit);

/* ---- the strict fake flash alone (FW-24) ---- */
typedef struct pbt_flash pbt_flash;
pbt_flash *pbt_flash_new(uint32_t sectors);
void pbt_flash_free(pbt_flash *f);
int pbt_flash_write(pbt_flash *f, uint32_t off, const uint8_t *data, size_t n);
int pbt_flash_erase(pbt_flash *f, uint32_t sector);
void pbt_flash_read(pbt_flash *f, uint32_t off, uint8_t *out, size_t n);

#endif /* PBT_SHIM_H */
