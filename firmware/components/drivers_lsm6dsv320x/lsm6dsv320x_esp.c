#include "lsm6dsv320x_esp.h"

#include "driver/i2c_master.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "rk/config.h"

#define I2C_TIMEOUT_MS 20

static i2c_master_bus_handle_t s_bus;
static i2c_master_dev_handle_t s_dev;

static int esp_write(void *ctx, uint8_t reg, const uint8_t *data, size_t n)
{
    (void)ctx;
    uint8_t buf[16];
    if (n + 1 > sizeof buf) return -1;
    buf[0] = reg;
    for (size_t i = 0; i < n; i++) buf[i + 1] = data[i];
    return i2c_master_transmit(s_dev, buf, n + 1, I2C_TIMEOUT_MS) == ESP_OK ? 0 : -1;
}

static int esp_read(void *ctx, uint8_t reg, uint8_t *data, size_t n)
{
    (void)ctx;
    return i2c_master_transmit_receive(s_dev, &reg, 1, data, n, I2C_TIMEOUT_MS) == ESP_OK ? 0 : -1;
}

static void esp_delay(void *ctx, uint32_t ms)
{
    (void)ctx;
    vTaskDelay(pdMS_TO_TICKS(ms) > 0 ? pdMS_TO_TICKS(ms) : 1);
}

bool lsm_esp_bus_init(imu_bus_t *bus)
{
    if (s_bus == NULL) {
        i2c_master_bus_config_t cfg = {
            .i2c_port = I2C_NUM_0,
            .sda_io_num = RK_PIN_I2C_SDA,
            .scl_io_num = RK_PIN_I2C_SCL,
            .clk_source = I2C_CLK_SRC_DEFAULT,
            .glitch_ignore_cnt = 7,
            .flags.enable_internal_pullup = true,
        };
        if (i2c_new_master_bus(&cfg, &s_bus) != ESP_OK) return false;
        i2c_device_config_t dev = {
            .dev_addr_length = I2C_ADDR_BIT_LEN_7,
            .device_address = RK_IMU_I2C_ADDR,
            .scl_speed_hz = RK_I2C_HZ,
        };
        if (i2c_master_bus_add_device(s_bus, &dev, &s_dev) != ESP_OK) return false;
    }
    *bus = (imu_bus_t){ esp_write, esp_read, esp_delay, NULL };
    return true;
}

int lsm_esp_i2c_scan(uint8_t *found, int max)
{
    int n = 0;
    for (uint8_t addr = 0x08; addr < 0x78 && n < max; addr++) {
        if (i2c_master_probe(s_bus, addr, I2C_TIMEOUT_MS) == ESP_OK) found[n++] = addr;
    }
    return n;
}
