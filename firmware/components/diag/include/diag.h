/* Serial diagnostics console (FW-30): one firmware image replaces the old probe programs
 * (i2cscan, micprobe, micscan, tapprobe, taptest, gyrofs). Parsing and dispatch are pure; each module registers the
 * handler for its command, so diag depends on no driver. The serial line reader is the device part (task 20, HW). */
#ifndef DIAG_H
#define DIAG_H

#include <stdint.h>

typedef enum {
    DIAG_HELP = 0,
    DIAG_STATUS,       /* status                 : the Status message, decoded */
    DIAG_RAW,          /* raw [n]                : dump n SI samples (default 100, max 10000) */
    DIAG_I2C_SCAN,     /* i2c scan               : list responding I2C addresses */
    DIAG_MIC_LEVEL,    /* mic level [ms]         : peak / RMS / clip count over ms (default 1000, max 60000) */
    DIAG_GYRO_SWEEP,   /* gyro sweep             : FS_G codes with power-down + readback (ADR 0004 bench test) */
    DIAG_TAP_PROBE,    /* tap probe [s]          : print tap gestures for s seconds (default 10, max 300) */
    DIAG_RESET_REASON, /* reset-reason           : reset reason, boot count, crash log */
    DIAG_CMD_COUNT
} diag_cmd_t;

typedef struct {
    diag_cmd_t cmd;
    uint32_t arg;
} diag_request_t;

typedef enum {
    DIAG_PARSE_OK = 0,
    DIAG_PARSE_EMPTY,
    DIAG_PARSE_UNKNOWN,
    DIAG_PARSE_BAD_ARG
} diag_parse_t;

typedef void (*diag_print_t)(void *ctx, const char *text);
typedef void (*diag_handler_t)(const diag_request_t *req, diag_print_t print, void *ctx);

typedef struct {
    diag_handler_t handler[DIAG_CMD_COUNT]; /* NULL: "not available in this build" */
} diag_table_t;

diag_parse_t diag_parse(const char *line, diag_request_t *out);

/* Parse one line and run its handler; prints help or an error otherwise. */
void diag_dispatch(const diag_table_t *table, const char *line, diag_print_t print, void *ctx);

#endif /* DIAG_H */
