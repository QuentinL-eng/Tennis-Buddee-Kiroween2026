/* BLE peripheral (ESP-IDF NimBLE only; FW-13, FW-14, FW-17): the GATT service exactly as generated from the
 * protocol schema (TB_GATT_*). The only file that includes BLE headers (structure.md).
 * Thin by design: control writes are copied into `cmd_out` (a queue of link_ble_cmd_t) for the link task; the
 * status read asks `read_status` for the current encoded Status. Sending is a notification on one characteristic. */
#ifndef LINK_BLE_H
#define LINK_BLE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "events.h"
#include "tb_proto/tb_proto.h"

#define LINK_BLE_NAME "TennisBuddee"
#define LINK_BLE_CMD_MAX 64u /* longest control message (RequestChunks: 63) */

typedef struct {
    uint8_t len;
    uint8_t data[LINK_BLE_CMD_MAX];
} link_ble_cmd_t;

typedef struct {
    evq_t *cmd_out;                                    /* link_ble_cmd_t items */
    size_t (*read_status)(uint8_t *buf, size_t cap);   /* encoded Status for a read; 0 = nothing */
} link_ble_cfg_t;

typedef enum {
    LINK_BLE_SENT = 0,
    LINK_BLE_BUSY = 1,        /* the BLE stack has no buffer now: try again soon */
    LINK_BLE_NO_PEER = -1,    /* not connected, or the peer did not subscribe to that characteristic */
    LINK_BLE_TOO_LONG = -2    /* the message does not fit the negotiated MTU */
} link_ble_send_t;

bool link_ble_start(const link_ble_cfg_t *cfg);
link_ble_send_t link_ble_send(tb_char_t ch, const uint8_t *msg, size_t len);
bool link_ble_connected(void);
bool link_ble_subscribed(tb_char_t ch);
uint32_t link_ble_free_buffers(void); /* free BLE message buffers: the extension leaves RK_EXT_RESERVED_BUFFERS of them */
uint32_t link_ble_min_free_buffers(void); /* fewest free buffers seen since boot (diag) */
uint16_t link_ble_mtu(void);           /* negotiated ATT MTU (23 until exchanged) */

#endif /* LINK_BLE_H */
