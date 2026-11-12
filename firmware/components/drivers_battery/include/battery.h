/* Battery voltage (FW-7). With no divider fitted the racket reports NotFitted; it never invents a voltage.
 * The ADC is read on the device (battery_esp.c); the conversion below is pure and host-tested. */
#ifndef BATTERY_H
#define BATTERY_H

#include <stdbool.h>

#include "tb_proto/tb_proto.h"

typedef struct {
    bool fitted;
    float volts; /* V at the battery; only meaningful when fitted */
} battery_reading_t;

/* Convert a calibrated ADC reading at the pin (millivolts) through the divider. */
battery_reading_t battery_from_pin_mv(int pin_mv, bool divider_fitted, float divider_ratio);

/* Fill the Status battery variant: not_fitted, or fitted with the voltage. */
void battery_to_status(const battery_reading_t *r, tb_status_t *status);

/* Device only: read A0 once (calibrated oneshot ADC). Returns NotFitted when RK_BATTERY_DIVIDER_FITTED is 0. */
battery_reading_t battery_read(void);

#endif /* BATTERY_H */
