/* Device bus for the LSM6DSV320X: ESP-IDF I2C master on the XIAO pins in config.h. */
#ifndef LSM6DSV320X_ESP_H
#define LSM6DSV320X_ESP_H

#include <stdbool.h>

#include "lsm6dsv320x.h"

/* Create the I2C bus and device and fill *bus. False if the bus cannot be created. */
bool lsm_esp_bus_init(imu_bus_t *bus);

/* Scan the bus (diag "i2c scan"): writes up to max addresses that ACK, returns how many were found. */
int lsm_esp_i2c_scan(uint8_t *found, int max);

#endif /* LSM6DSV320X_ESP_H */
