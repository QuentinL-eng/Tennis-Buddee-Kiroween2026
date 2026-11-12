/* The element of the sampling -> pipeline ring (FW-8). Lives with the ring buffer because both of its users
 * may depend on the ring (structure.md) and neither may depend on the other. */
#ifndef SAMPLE_RING_H
#define SAMPLE_RING_H

#include <stdint.h>

#include "rk/units.h"

typedef struct {
    uint32_t index; /* running sample index at RK_SAMPLE_RATE_HZ; its time is index / rate. A jump is a gap */
    rk_sample_t s;  /* SI, sensor frame, from rk_sample_from_raw */
} ring_sample_t;

#endif /* SAMPLE_RING_H */
