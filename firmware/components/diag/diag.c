#include "diag.h"

#include <stdbool.h>
#include <stddef.h>
#include <string.h>

#define MAX_TOKENS 4
#define MAX_TOKEN 16

typedef struct {
    const char *words[2]; /* one or two words; second NULL if one */
    diag_cmd_t cmd;
    bool has_arg;
    uint32_t def, max;
    const char *usage;
} cmd_spec_t;

static const cmd_spec_t SPECS[] = {
    { { "help", NULL }, DIAG_HELP, false, 0, 0, "help" },
    { { "status", NULL }, DIAG_STATUS, false, 0, 0, "status" },
    { { "raw", NULL }, DIAG_RAW, true, 100, 10000, "raw [samples]" },
    { { "i2c", "scan" }, DIAG_I2C_SCAN, false, 0, 0, "i2c scan" },
    { { "mic", "level" }, DIAG_MIC_LEVEL, true, 1000, 60000, "mic level [ms]" },
    { { "gyro", "sweep" }, DIAG_GYRO_SWEEP, false, 0, 0, "gyro sweep" },
    { { "tap", "probe" }, DIAG_TAP_PROBE, true, 10, 300, "tap probe [s]" },
    { { "reset-reason", NULL }, DIAG_RESET_REASON, false, 0, 0, "reset-reason" },
};
#define NSPECS (sizeof SPECS / sizeof SPECS[0])

static int tokenize(const char *line, char tok[MAX_TOKENS][MAX_TOKEN])
{
    int n = 0;
    while (*line) {
        while (*line == ' ' || *line == '\t' || *line == '\r' || *line == '\n') line++;
        if (!*line) break;
        if (n == MAX_TOKENS) return -1; /* too many words */
        size_t len = 0;
        while (*line && *line != ' ' && *line != '\t' && *line != '\r' && *line != '\n') {
            if (len + 1 >= MAX_TOKEN) return -1; /* word too long */
            char c = *line++;
            tok[n][len++] = (c >= 'A' && c <= 'Z') ? (char)(c - 'A' + 'a') : c;
        }
        tok[n++][len] = '\0';
    }
    return n;
}

static bool parse_u32(const char *s, uint32_t *out)
{
    uint32_t v = 0;
    if (!*s) return false;
    for (; *s; s++) {
        if (*s < '0' || *s > '9') return false;
        if (v > 429496729u) return false; /* would overflow */
        v = v * 10u + (uint32_t)(*s - '0');
    }
    *out = v;
    return true;
}

diag_parse_t diag_parse(const char *line, diag_request_t *out)
{
    char tok[MAX_TOKENS][MAX_TOKEN];
    int n = tokenize(line, tok);
    if (n == 0) return DIAG_PARSE_EMPTY;
    if (n < 0) return DIAG_PARSE_BAD_ARG;
    for (size_t i = 0; i < NSPECS; i++) {
        const cmd_spec_t *s = &SPECS[i];
        int words = s->words[1] ? 2 : 1;
        if (n < words || strcmp(tok[0], s->words[0]) != 0 || (words == 2 && strcmp(tok[1], s->words[1]) != 0)) {
            continue;
        }
        out->cmd = s->cmd;
        out->arg = s->def;
        int extra = n - words;
        if (extra == 0) return DIAG_PARSE_OK;
        if (!s->has_arg || extra > 1) return DIAG_PARSE_BAD_ARG;
        uint32_t v;
        if (!parse_u32(tok[words], &v) || v == 0 || v > s->max) return DIAG_PARSE_BAD_ARG;
        out->arg = v;
        return DIAG_PARSE_OK;
    }
    return DIAG_PARSE_UNKNOWN;
}

static void print_help(diag_print_t print, void *ctx)
{
    print(ctx, "commands:\n");
    for (size_t i = 0; i < NSPECS; i++) {
        print(ctx, "  ");
        print(ctx, SPECS[i].usage);
        print(ctx, "\n");
    }
}

void diag_dispatch(const diag_table_t *table, const char *line, diag_print_t print, void *ctx)
{
    diag_request_t req;
    switch (diag_parse(line, &req)) {
    case DIAG_PARSE_EMPTY:
        return;
    case DIAG_PARSE_UNKNOWN:
        print(ctx, "unknown command (type help)\n");
        return;
    case DIAG_PARSE_BAD_ARG:
        print(ctx, "bad argument (type help)\n");
        return;
    case DIAG_PARSE_OK:
        break;
    }
    if (req.cmd == DIAG_HELP) {
        print_help(print, ctx);
    } else if (table->handler[req.cmd] == NULL) {
        print(ctx, "not available in this build\n");
    } else {
        table->handler[req.cmd](&req, print, ctx);
    }
}
