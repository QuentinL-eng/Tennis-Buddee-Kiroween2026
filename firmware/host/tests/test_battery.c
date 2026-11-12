/* Firmware task 16: battery honesty (FW-7). */
#include "unity.h"

#include "battery.h"
#include "rk/config.h"

void setUp(void) {}
void tearDown(void) {}

static void test_no_divider_reports_not_fitted_never_a_voltage(void)
{
    battery_reading_t r = battery_from_pin_mv(1850, false, RK_BATTERY_DIVIDER_RATIO);
    TEST_ASSERT_FALSE(r.fitted);
    tb_status_t s = { 0 };
    s.battery.tag = TB_STATUS_BATTERY_FITTED; /* whatever was there before */
    battery_to_status(&r, &s);
    TEST_ASSERT_EQUAL_INT(TB_STATUS_BATTERY_NOT_FITTED, s.battery.tag);
}

static void test_current_board_has_no_divider(void)
{
    TEST_ASSERT_EQUAL_INT(0, RK_BATTERY_DIVIDER_FITTED);
}

static void test_divider_voltage_within_one_percent(void)
{
    /* synthetic pin readings for a 1S LiPo from empty to full, through 220k/220k */
    const int pin_mv[] = { 1600, 1750, 1850, 1950, 2100 };
    const float batt_v[] = { 3.2f, 3.5f, 3.7f, 3.9f, 4.2f };
    for (int i = 0; i < 5; i++) {
        battery_reading_t r = battery_from_pin_mv(pin_mv[i], true, RK_BATTERY_DIVIDER_RATIO);
        TEST_ASSERT_TRUE(r.fitted);
        TEST_ASSERT_FLOAT_WITHIN(0.01f * batt_v[i], batt_v[i], r.volts);
        tb_status_t s = { 0 };
        battery_to_status(&r, &s);
        TEST_ASSERT_EQUAL_INT(TB_STATUS_BATTERY_FITTED, s.battery.tag);
        TEST_ASSERT_FLOAT_WITHIN(0.002f, batt_v[i], tb_status_battery_fitted_voltage_si(&s));
    }
}

static void test_failed_adc_read_is_not_a_voltage(void)
{
    battery_reading_t r = battery_from_pin_mv(-1, true, RK_BATTERY_DIVIDER_RATIO);
    TEST_ASSERT_FALSE(r.fitted);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_no_divider_reports_not_fitted_never_a_voltage);
    RUN_TEST(test_current_board_has_no_divider);
    RUN_TEST(test_divider_voltage_within_one_percent);
    RUN_TEST(test_failed_adc_read_is_not_a_voltage);
    return UNITY_END();
}
