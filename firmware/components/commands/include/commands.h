/* App -> racket commands on the control characteristic (FW-17..FW-20). Pure, host-tested; the link task calls
 * cmd_handle for every write and carries out what the result asks (send, reboot).
 * Every command gets exactly one CommandResponse with its seq. A message that is not a control command, or does
 * not decode, is answered with out_of_range and changes nothing. SetMode takes production or raw_debug; any other value is
 * refused. raw_debug adds the raw extension (link_ext.h); the mode is production at every boot. */
#ifndef COMMANDS_H
#define COMMANDS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "crashlog.h"
#include "fwconfig.h"
#include "kvstore.h"
#include "link_sm.h"
#include "shots.h"
#include "tb_proto/tb_proto.h"

typedef struct {
    link_sm_t *link;
    fwconfig_t *config;
    const kvstore_t *kv;
    shots_clock_t *clock;
    tb_mode_t mode;
} cmd_ctx_t;

typedef struct {
    tb_command_response_t resp;
    bool send_crash_log;      /* send `crash_log` on the status characteristic after the response */
    tb_crash_log_t crash_log;
    bool reboot;              /* restart once the response is out */
    bool config_changed;      /* a new shot config was stored (takes effect for the next shot) */
} cmd_result_t;

void cmd_handle(cmd_ctx_t *c, const uint8_t *msg, size_t len, uint32_t uptime_ms, cmd_result_t *out);

#endif /* COMMANDS_H */
