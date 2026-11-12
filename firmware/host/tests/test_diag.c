/* Firmware task 20: diag console parser and dispatch (FW-30). */
#include "unity.h"

#include <string.h>

#include "diag.h"

void setUp(void) {}
void tearDown(void) {}

static void expect(const char *line, diag_cmd_t cmd, uint32_t arg)
{
    diag_request_t r;
    TEST_ASSERT_EQUAL_INT_MESSAGE(DIAG_PARSE_OK, diag_parse(line, &r), line);
    TEST_ASSERT_EQUAL_INT_MESSAGE(cmd, r.cmd, line);
    TEST_ASSERT_EQUAL_UINT32_MESSAGE(arg, r.arg, line);
}

static void expect_err(const char *line, diag_parse_t err)
{
    diag_request_t r;
    TEST_ASSERT_EQUAL_INT_MESSAGE(err, diag_parse(line, &r), line);
}

static void test_every_command_with_defaults(void)
{
    expect("help", DIAG_HELP, 0);
    expect("status", DIAG_STATUS, 0);
    expect("raw", DIAG_RAW, 100);
    expect("i2c scan", DIAG_I2C_SCAN, 0);
    expect("mic level", DIAG_MIC_LEVEL, 1000);
    expect("gyro sweep", DIAG_GYRO_SWEEP, 0);
    expect("tap probe", DIAG_TAP_PROBE, 10);
    expect("reset-reason", DIAG_RESET_REASON, 0);
}

static void test_arguments_and_limits(void)
{
    expect("raw 448", DIAG_RAW, 448);
    expect("raw 10000", DIAG_RAW, 10000);
    expect("mic level 250", DIAG_MIC_LEVEL, 250);
    expect("tap probe 300", DIAG_TAP_PROBE, 300);
    expect_err("raw 10001", DIAG_PARSE_BAD_ARG);
    expect_err("raw 0", DIAG_PARSE_BAD_ARG);
    expect_err("raw -5", DIAG_PARSE_BAD_ARG);
    expect_err("raw 12abc", DIAG_PARSE_BAD_ARG);
    expect_err("raw 99999999999", DIAG_PARSE_BAD_ARG);
    expect_err("status now", DIAG_PARSE_BAD_ARG); /* takes no argument */
    expect_err("raw 1 2", DIAG_PARSE_BAD_ARG);
}

static void test_whitespace_case_and_junk(void)
{
    expect("  RAW   20\r\n", DIAG_RAW, 20);
    expect("\tGyro Sweep", DIAG_GYRO_SWEEP, 0);
    expect_err("", DIAG_PARSE_EMPTY);
    expect_err("   \r\n", DIAG_PARSE_EMPTY);
    expect_err("reboot", DIAG_PARSE_UNKNOWN);
    expect_err("i2c", DIAG_PARSE_UNKNOWN); /* needs "scan" */
    expect_err("gyro fs", DIAG_PARSE_UNKNOWN);
    expect_err("averyveryverylongword", DIAG_PARSE_BAD_ARG);
    expect_err("a b c d e", DIAG_PARSE_BAD_ARG);
}

static char out[1024];
static int calls;
static diag_request_t last;

static void print(void *ctx, const char *s)
{
    (void)ctx;
    strncat(out, s, sizeof out - strlen(out) - 1);
}

static void raw_handler(const diag_request_t *req, diag_print_t p, void *ctx)
{
    calls++;
    last = *req;
    p(ctx, "raw ok\n");
}

static void test_dispatch(void)
{
    diag_table_t t;
    memset(&t, 0, sizeof t);
    t.handler[DIAG_RAW] = raw_handler;
    out[0] = '\0';
    diag_dispatch(&t, "raw 5", print, NULL);
    TEST_ASSERT_EQUAL_INT(1, calls);
    TEST_ASSERT_EQUAL_UINT32(5, last.arg);
    TEST_ASSERT_EQUAL_STRING("raw ok\n", out);
    out[0] = '\0';
    diag_dispatch(&t, "i2c scan", print, NULL);
    TEST_ASSERT_EQUAL_STRING("not available in this build\n", out);
    out[0] = '\0';
    diag_dispatch(&t, "nope", print, NULL);
    TEST_ASSERT_EQUAL_STRING("unknown command (type help)\n", out);
    out[0] = '\0';
    diag_dispatch(&t, "help", print, NULL);
    TEST_ASSERT_NOT_NULL(strstr(out, "gyro sweep"));
    TEST_ASSERT_NOT_NULL(strstr(out, "mic level [ms]"));
    out[0] = '\0';
    diag_dispatch(&t, "", print, NULL);
    TEST_ASSERT_EQUAL_STRING("", out);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_every_command_with_defaults);
    RUN_TEST(test_arguments_and_limits);
    RUN_TEST(test_whitespace_case_and_junk);
    RUN_TEST(test_dispatch);
    return UNITY_END();
}
