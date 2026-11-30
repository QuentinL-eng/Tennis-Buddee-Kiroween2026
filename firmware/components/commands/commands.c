/* Command dispatch. See commands.h. */
#include "commands.h"

#include <string.h>

static void reply(cmd_result_t *out, uint8_t seq, uint8_t id, tb_command_result_t r)
{
    out->resp.seq = seq;
    out->resp.command_id = id;
    out->resp.result = r;
}

void cmd_handle(cmd_ctx_t *c, const uint8_t *msg, size_t len, uint32_t uptime_ms, cmd_result_t *out)
{
    memset(out, 0, sizeof *out);
    const uint8_t id = len > 0 ? msg[0] : 0;
    const uint8_t seq = len > 1 ? msg[1] : 0; /* every control message starts id, seq */
    reply(out, seq, id, TB_COMMAND_RESULT_OUT_OF_RANGE); /* until a handler says otherwise */
    if (len < 2 || tb_msg_characteristic(id) != TB_CHAR_CONTROL) return;

    switch (id) {
    case TB_MSG_SET_TIME: {
        tb_set_time_t m;
        if (tb_set_time_decode(&m, msg, len) != TB_OK) return;
        shots_clock_set(c->clock, m.unix_ms, uptime_ms);
        reply(out, m.seq, id, TB_COMMAND_RESULT_OK);
        return;
    }
    case TB_MSG_SET_SHOT_CONFIG: {
        tb_set_shot_config_t m;
        if (tb_set_shot_config_decode(&m, msg, len) != TB_OK) return;
        const tb_command_result_t r = fwconfig_apply(c->config, &m, c->kv);
        out->config_changed = r == TB_COMMAND_RESULT_OK;
        reply(out, m.seq, id, r);
        return;
    }
    case TB_MSG_SET_MODE: {
        tb_set_mode_t m;
        if (tb_set_mode_decode(&m, msg, len) != TB_OK) return;
        /* FW-17: production and raw_debug only. raw_debug adds the middle-out raw extension (capture spec CAP-37) and
         * is left on reboot: the mode starts as production every boot. */
        if (m.mode == TB_MODE_PRODUCTION || m.mode == TB_MODE_RAW_DEBUG) {
            c->mode = m.mode;
            reply(out, m.seq, id, TB_COMMAND_RESULT_OK);
        } else {
            reply(out, m.seq, id, TB_COMMAND_RESULT_OUT_OF_RANGE);
        }
        return;
    }
    case TB_MSG_ACK_SHOT: {
        tb_ack_shot_t m;
        if (tb_ack_shot_decode(&m, msg, len) != TB_OK) return;
        reply(out, m.seq, id, link_sm_on_ack(c->link, m.shot_id));
        return;
    }
    case TB_MSG_REQUEST_CHUNKS: {
        tb_request_chunks_t m;
        if (tb_request_chunks_decode(&m, msg, len) != TB_OK) return;
        reply(out, m.seq, id, link_sm_on_request_chunks(c->link, m.shot_id, m.chunks, m.chunks_count));
        return;
    }
    case TB_MSG_READ_CRASH_LOG: {
        tb_read_crash_log_t m;
        if (tb_read_crash_log_decode(&m, msg, len) != TB_OK) return;
        const bool ok = crashlog_read(c->kv, &out->crash_log) == KV_OK;
        out->send_crash_log = ok;
        reply(out, m.seq, id, ok ? TB_COMMAND_RESULT_OK : TB_COMMAND_RESULT_STORAGE_ERROR);
        return;
    }
    case TB_MSG_REBOOT: {
        tb_reboot_t m;
        if (tb_reboot_decode(&m, msg, len) != TB_OK) return;
        out->reboot = true;
        reply(out, m.seq, id, TB_COMMAND_RESULT_OK);
        return;
    }
    default:
        return; /* a control id this firmware does not know */
    }
}
