/* INMP441 on the ESP32-C3: I2S standard (Philips) RX, 32-bit slots, left channel (L/R pin to GND), DMA.
 * See inmp441.h. */
#include "inmp441.h"

#include "driver/i2s_std.h"
#include "rk/config.h"

static i2s_chan_handle_t s_rx;

inmp_status_t inmp_start(void)
{
    const inmp_wiring_t w = { RK_PIN_MIC_SCK, RK_PIN_MIC_WS, RK_PIN_MIC_SD, false, RK_MIC_RATE_HZ };
    return inmp_start_with(&w);
}

void inmp_stop(void)
{
    if (s_rx == NULL) return;
    i2s_channel_disable(s_rx);
    i2s_del_channel(s_rx);
    s_rx = NULL;
}

inmp_status_t inmp_start_with(const inmp_wiring_t *w)
{
    if (s_rx != NULL) return INMP_OK;
    i2s_chan_config_t cc = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_0, I2S_ROLE_MASTER);
    cc.dma_frame_num = RK_MIC_FRAME_SAMPLES;
    if (i2s_new_channel(&cc, NULL, &s_rx) != ESP_OK) return INMP_ERR_I2S;
    i2s_std_config_t sc = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(w->rate_hz),
        .slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_32BIT, I2S_SLOT_MODE_MONO),
        .gpio_cfg = {
            .mclk = I2S_GPIO_UNUSED,
            .bclk = w->sck,
            .ws = w->ws,
            .dout = I2S_GPIO_UNUSED,
            .din = w->sd,
        },
    };
    sc.slot_cfg.slot_mask = w->right ? I2S_STD_SLOT_RIGHT : I2S_STD_SLOT_LEFT;
    if (i2s_channel_init_std_mode(s_rx, &sc) != ESP_OK || i2s_channel_enable(s_rx) != ESP_OK) {
        i2s_del_channel(s_rx);
        s_rx = NULL;
        return INMP_ERR_I2S;
    }
    return INMP_OK;
}

inmp_status_t inmp_read(int32_t *slots, size_t n, size_t *got, uint32_t timeout_ms)
{
    *got = 0;
    if (s_rx == NULL) return INMP_ERR_I2S;
    size_t bytes = 0;
    esp_err_t err = i2s_channel_read(s_rx, slots, n * sizeof slots[0], &bytes, timeout_ms);
    *got = bytes / sizeof slots[0];
    return err == ESP_OK ? INMP_OK : INMP_ERR_I2S;
}
