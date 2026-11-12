/* Device ADC read for battery.h: XIAO ESP32-C3 pin A0 = GPIO2 = ADC1 channel 2, calibrated oneshot read. */
#include "battery.h"

#include "esp_adc/adc_cali.h"
#include "esp_adc/adc_cali_scheme.h"
#include "esp_adc/adc_oneshot.h"
#include "rk/config.h"

battery_reading_t battery_read(void)
{
#if RK_BATTERY_DIVIDER_FITTED
    adc_oneshot_unit_handle_t unit;
    adc_oneshot_unit_init_cfg_t ucfg = { .unit_id = ADC_UNIT_1 };
    if (adc_oneshot_new_unit(&ucfg, &unit) != ESP_OK) return battery_from_pin_mv(-1, true, 0);
    adc_oneshot_chan_cfg_t ccfg = { .atten = ADC_ATTEN_DB_12, .bitwidth = ADC_BITWIDTH_DEFAULT };
    adc_cali_handle_t cali = NULL;
    adc_cali_curve_fitting_config_t cal = { .unit_id = ADC_UNIT_1, .atten = ADC_ATTEN_DB_12,
                                            .bitwidth = ADC_BITWIDTH_DEFAULT };
    int raw = 0, mv = -1;
    if (adc_oneshot_config_channel(unit, ADC_CHANNEL_2, &ccfg) == ESP_OK &&
        adc_cali_create_scheme_curve_fitting(&cal, &cali) == ESP_OK &&
        adc_oneshot_read(unit, ADC_CHANNEL_2, &raw) == ESP_OK) {
        adc_cali_raw_to_voltage(cali, raw, &mv);
    }
    if (cali != NULL) adc_cali_delete_scheme_curve_fitting(cali);
    adc_oneshot_del_unit(unit);
    return battery_from_pin_mv(mv, true, RK_BATTERY_DIVIDER_RATIO);
#else
    return battery_from_pin_mv(0, false, RK_BATTERY_DIVIDER_RATIO); /* FW-7: no divider on this board */
#endif
}
