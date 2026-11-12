/* Pure battery logic, shared by the device and the host tests. */
#include "battery.h"

battery_reading_t battery_from_pin_mv(int pin_mv, bool divider_fitted, float divider_ratio)
{
    battery_reading_t r = { false, 0.0f };
    if (!divider_fitted || pin_mv < 0) return r; /* no divider (or no reading): say so, never guess */
    r.fitted = true;
    r.volts = (float)pin_mv * 0.001f * divider_ratio;
    return r;
}

void battery_to_status(const battery_reading_t *r, tb_status_t *status)
{
    if (!r->fitted) {
        status->battery.tag = TB_STATUS_BATTERY_NOT_FITTED;
        return;
    }
    status->battery.tag = TB_STATUS_BATTERY_FITTED;
    if (tb_status_battery_fitted_voltage_set_si(status, r->volts) != TB_OK) {
        status->battery.tag = TB_STATUS_BATTERY_NOT_FITTED; /* out of the wire range: not a believable reading */
    }
}
