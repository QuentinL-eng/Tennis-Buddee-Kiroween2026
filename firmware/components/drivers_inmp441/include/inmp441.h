/* INMP441 I2S microphone driver (FW-6).
 * The mic sends 24-bit two's complement, MSB first, in a 32-bit slot; after bit 24 its data line floats, so the
 * low byte of each slot is not data and is ignored. The pure helpers below run on the host; inmp441_esp.c owns the
 * I2S DMA channel on the racket.
 * Byte-order check at boot, judged around the mean (this PCB's mic carries a large, slowly drifting offset): in a
 * quiet room real audio varies a little, but never less than the mic's own noise. A stuck line repeats one value;
 * swapped bytes vary near full scale; 24-bit data right-aligned in the slot varies by a few counts. */
#ifndef INMP441_H
#define INMP441_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef enum {
    INMP_OK = 0,
    INMP_ERR_STUCK = -1,      /* every sample the same: no mic, or SD not wired */
    INMP_ERR_BYTE_ORDER = -2, /* a quiet room reads loud: byte order or slot alignment is wrong */
    INMP_ERR_I2S = -3,        /* the I2S driver failed */
    INMP_ERR_ARG = -4
} inmp_status_t;

/* One 32-bit I2S slot -> 24-bit sample (sign kept, low byte dropped). */
static inline int32_t inmp_sample(int32_t slot)
{
    /* clear the floating low byte first, then divide: exact (no rounding toward zero), and no shift of a
     * negative number */
    return (int32_t)((uint32_t)slot & 0xFFFFFF00u) / 256;
}

/* Convert n slots in place to 24-bit samples; returns how many are clipped (|x| >= RK_MIC_CLIP_COUNTS). */
uint32_t inmp_convert(int32_t *buf, size_t n);

/* The boot check on n slots captured in quiet (n >= 64): at least two values differ, and the median distance
 * from the mean is at least RK_MIC_NOISE_MIN_COUNTS and below RK_MIC_QUIET_MAX_COUNTS. */
inmp_status_t inmp_check_format(const int32_t *slots, size_t n);

typedef struct {
    int sck, ws, sd;  /* GPIO numbers */
    bool right;       /* data in the right slot (L/R pin high) */
    uint32_t rate_hz;
} inmp_wiring_t;

#ifdef ESP_PLATFORM
/* Start I2S RX DMA at RK_MIC_RATE_HZ, mono left slot, pins from config.h. */
inmp_status_t inmp_start(void);
/* Bench: start with explicit wiring (the boot-time wiring scan), and stop again. */
inmp_status_t inmp_start_with(const inmp_wiring_t *w);
void inmp_stop(void);
/* Read up to n slots (blocks up to timeout_ms). *got = slots read. */
inmp_status_t inmp_read(int32_t *slots, size_t n, size_t *got, uint32_t timeout_ms);
#endif

#endif /* INMP441_H */
