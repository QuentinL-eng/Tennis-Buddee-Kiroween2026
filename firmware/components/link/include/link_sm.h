/* Acked shot delivery, protocol side only (FW-15, FW-16): no BLE calls, so it runs on the host.
 * One shot is in flight at a time: ShotSummary, then the window as WindowChunks. The app re-requests missing chunks
 * (RequestChunks) and acknowledges the shot (AckShot); only an ack frees the backlog record. With no ack
 * RK_LINK_RESEND_MS after the last packet, the whole shot is sent again. A disconnect restarts the shot on reconnect.
 * A record whose payload is not a whole packed shot with the record's own shot id is dropped and counted, never sent:
 * one bad record must not hold up the shots behind it (FW-16, FW-22).
 * The BLE glue (link_ble.c, task 17) feeds connection state, commands and a transmit callback into this. */
#ifndef LINK_SM_H
#define LINK_SM_H

#include <stdbool.h>
#include <stdint.h>

#include "backlog.h"
#include "rk/config.h"
#include "rk/units.h"
#include "tb_proto/tb_proto.h"

#define LINK_SAMPLES_PER_CHUNK 8u
#define LINK_CHUNKS (RK_WINDOW_SAMPLES / LINK_SAMPLES_PER_CHUNK)

_Static_assert(RK_WINDOW_SAMPLES % LINK_SAMPLES_PER_CHUNK == 0, "whole chunks per window");
_Static_assert(LINK_CHUNKS <= 64, "chunk bitmap is 64 bits");

/* Transmit one encoded message. Return 0 when queued, non-zero when the BLE queue is full (try again later). */
typedef struct {
    int (*send)(void *ctx, const uint8_t *msg, size_t len);
    void *ctx;
} link_tx_t;

typedef struct {
    backlog_t *backlog;
    link_tx_t tx;
    bool connected;
    bool in_flight;
    bool tx_blocked;           /* the last poll met a full transmit queue */
    backlog_entry_t rec;       /* the shot being delivered */
    uint8_t payload[BACKLOG_MAX_PAYLOAD];
    uint32_t len;
    uint32_t next;             /* 0 = summary, 1..LINK_CHUNKS = chunk next-1, beyond = all sent */
    uint64_t resend;           /* chunks the app asked for again */
    uint32_t last_sent_ms;
    uint32_t resends;          /* full re-sends after a missing ack (Status / diag) */
    uint32_t rejected;         /* records refused as unsound and dropped (also counted in backlog crc_errors) */
} link_sm_t;

/* Shot ids stay unique across reboots, so the app's de-duplication never discards a new shot. */
static inline uint32_t link_shot_id(uint16_t boot_count, uint16_t shot_in_boot)
{
    return ((uint32_t)boot_count << 16) | shot_in_boot;
}

/* Build a backlog payload: [u16 summary length][ShotSummary message][3 x f32 scales][448 x 9 int16 counts].
 * Returns the payload length or -1. The summary must carry the shot id and window_chunks = LINK_CHUNKS. */
int link_pack_shot(const tb_shot_summary_t *summary, const int16_t counts[RK_WINDOW_SAMPLES][9],
                   const rk_scales_t *scales, uint8_t *out, size_t cap);

void link_sm_init(link_sm_t *l, backlog_t *backlog, const link_tx_t *tx);
void link_sm_connected(link_sm_t *l, bool up, uint32_t now_ms);

/* Send as much as the transmit queue accepts. Call often (and after every command). */
void link_sm_poll(link_sm_t *l, uint32_t now_ms);

/* True when the last poll left nothing waiting to go out: connected, the queue accepted everything, no chunk is
 * re-requested, and the shot in flight (if any) is fully sent and only waits for its ack. Only then may lower-priority
 * traffic (the raw extension, link_ext.h) use the link (CAP-41). */
bool link_sm_drained(const link_sm_t *l);

/* App commands. Return the protocol CommandResult. */
tb_command_result_t link_sm_on_ack(link_sm_t *l, uint32_t shot_id);
tb_command_result_t link_sm_on_request_chunks(link_sm_t *l, uint32_t shot_id, const uint8_t *chunks, size_t n);

#endif /* LINK_SM_H */
