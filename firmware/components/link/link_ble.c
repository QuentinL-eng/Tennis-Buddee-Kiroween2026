/* NimBLE peripheral. See link_ble.h. */
#include "link_ble.h"

#include <string.h>

#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "host/ble_hs.h"
#include "host/util/util.h"
#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"

static const char *TAG = "ble";
static link_ble_cfg_t s_cfg;
static portMUX_TYPE s_mux = portMUX_INITIALIZER_UNLOCKED;
static uint16_t s_conn = BLE_HS_CONN_HANDLE_NONE; /* guarded by s_mux, like the two below */
static uint16_t s_mtu = BLE_ATT_MTU_DFLT;
static bool s_sub[TB_CHAR_COUNT];
static uint16_t s_handle[TB_CHAR_COUNT];
static uint8_t s_own_addr_type;
static uint32_t s_min_free = UINT32_MAX; /* fewest free message buffers seen by link_ble_free_buffers */

static const ble_uuid128_t SVC_UUID = BLE_UUID128_INIT(TB_GATT_SERVICE_UUID128);
static const ble_uuid128_t CHR_UUID[TB_CHAR_COUNT] = {
    [TB_CHAR_SHOTS] = BLE_UUID128_INIT(TB_GATT_SHOTS_UUID128),
    [TB_CHAR_CONTROL] = BLE_UUID128_INIT(TB_GATT_CONTROL_UUID128),
    [TB_CHAR_STATUS] = BLE_UUID128_INIT(TB_GATT_STATUS_UUID128),
    [TB_CHAR_POSE] = BLE_UUID128_INIT(TB_GATT_POSE_UUID128),
};

#define FLAGS(p) ((((p) & TB_GATT_PROP_READ) ? BLE_GATT_CHR_F_READ : 0) | \
                  (((p) & TB_GATT_PROP_WRITE) ? BLE_GATT_CHR_F_WRITE : 0) | \
                  (((p) & TB_GATT_PROP_NOTIFY) ? BLE_GATT_CHR_F_NOTIFY : 0))

static int access_cb(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctxt, void *arg)
{
    (void)conn;
    (void)attr;
    const tb_char_t ch = (tb_char_t)(intptr_t)arg;
    if (ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR && ch == TB_CHAR_STATUS) {
        uint8_t buf[TB_STATUS_MAX_SIZE];
        const size_t n = s_cfg.read_status != NULL ? s_cfg.read_status(buf, sizeof buf) : 0;
        return os_mbuf_append(ctxt->om, buf, n) == 0 ? 0 : BLE_ATT_ERR_INSUFFICIENT_RES;
    }
    if (ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR && ch == TB_CHAR_CONTROL) {
        link_ble_cmd_t c = { 0 };
        const uint16_t len = OS_MBUF_PKTLEN(ctxt->om);
        if (len == 0 || len > LINK_BLE_CMD_MAX) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
        uint16_t got = 0;
        if (ble_hs_mbuf_to_flat(ctxt->om, c.data, sizeof c.data, &got) != 0) return BLE_ATT_ERR_UNLIKELY;
        c.len = (uint8_t)got;
        /* a full queue is an error the app sees (it retries), never a silently dropped command */
        return evq_send(s_cfg.cmd_out, &c, 0) ? 0 : BLE_ATT_ERR_INSUFFICIENT_RES;
    }
    return BLE_ATT_ERR_UNLIKELY;
}

static const struct ble_gatt_svc_def SERVICES[] = {
    {
        .type = BLE_GATT_SVC_TYPE_PRIMARY,
        .uuid = &SVC_UUID.u,
        .characteristics = (struct ble_gatt_chr_def[]){
            { .uuid = &CHR_UUID[TB_CHAR_SHOTS].u, .access_cb = access_cb, .arg = (void *)TB_CHAR_SHOTS,
              .flags = FLAGS(TB_GATT_SHOTS_PROPS), .val_handle = &s_handle[TB_CHAR_SHOTS] },
            { .uuid = &CHR_UUID[TB_CHAR_CONTROL].u, .access_cb = access_cb, .arg = (void *)TB_CHAR_CONTROL,
              .flags = FLAGS(TB_GATT_CONTROL_PROPS), .val_handle = &s_handle[TB_CHAR_CONTROL] },
            { .uuid = &CHR_UUID[TB_CHAR_STATUS].u, .access_cb = access_cb, .arg = (void *)TB_CHAR_STATUS,
              .flags = FLAGS(TB_GATT_STATUS_PROPS), .val_handle = &s_handle[TB_CHAR_STATUS] },
            { .uuid = &CHR_UUID[TB_CHAR_POSE].u, .access_cb = access_cb, .arg = (void *)TB_CHAR_POSE,
              .flags = FLAGS(TB_GATT_POSE_PROPS), .val_handle = &s_handle[TB_CHAR_POSE] },
            { 0 },
        },
    },
    { 0 },
};

static void advertise(void);

static int gap_event(struct ble_gap_event *ev, void *arg)
{
    (void)arg;
    switch (ev->type) {
    case BLE_GAP_EVENT_CONNECT:
        if (ev->connect.status != 0) {
            advertise();
            break;
        }
        taskENTER_CRITICAL(&s_mux);
        s_conn = ev->connect.conn_handle;
        s_mtu = BLE_ATT_MTU_DFLT;
        memset(s_sub, 0, sizeof s_sub);
        taskEXIT_CRITICAL(&s_mux);
        ESP_LOGI(TAG, "connected");
        break;
    case BLE_GAP_EVENT_DISCONNECT:
        taskENTER_CRITICAL(&s_mux);
        s_conn = BLE_HS_CONN_HANDLE_NONE;
        memset(s_sub, 0, sizeof s_sub);
        taskEXIT_CRITICAL(&s_mux);
        ESP_LOGI(TAG, "disconnected (reason 0x%x)", ev->disconnect.reason);
        advertise();
        break;
    case BLE_GAP_EVENT_MTU:
        taskENTER_CRITICAL(&s_mux);
        s_mtu = ev->mtu.value;
        taskEXIT_CRITICAL(&s_mux);
        ESP_LOGI(TAG, "MTU %u (payload %u; protocol assumes %u)", ev->mtu.value, ev->mtu.value - 3u,
                 (unsigned)TB_PROTO_MTU_PAYLOAD);
        break;
    case BLE_GAP_EVENT_SUBSCRIBE:
        ESP_LOGI(TAG, "subscribe handle %u notify %u", ev->subscribe.attr_handle, ev->subscribe.cur_notify);
        for (int i = 0; i < TB_CHAR_COUNT; i++) {
            if (s_handle[i] == ev->subscribe.attr_handle) {
                taskENTER_CRITICAL(&s_mux);
                s_sub[i] = ev->subscribe.cur_notify;
                taskEXIT_CRITICAL(&s_mux);
            }
        }
        break;
    case BLE_GAP_EVENT_ADV_COMPLETE:
        advertise();
        break;
    default:
        break;
    }
    return 0;
}

static void advertise(void)
{
    struct ble_hs_adv_fields f = { 0 };
    f.flags = BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP;
    f.uuids128 = (ble_uuid128_t *)&SVC_UUID;
    f.num_uuids128 = 1;
    f.uuids128_is_complete = 1;
    struct ble_hs_adv_fields rsp = { 0 };
    rsp.name = (const uint8_t *)LINK_BLE_NAME;
    rsp.name_len = sizeof LINK_BLE_NAME - 1;
    rsp.name_is_complete = 1;
    struct ble_gap_adv_params p = { .conn_mode = BLE_GAP_CONN_MODE_UND, .disc_mode = BLE_GAP_DISC_MODE_GEN };
    if (ble_gap_adv_set_fields(&f) != 0 || ble_gap_adv_rsp_set_fields(&rsp) != 0 ||
        ble_gap_adv_start(s_own_addr_type, NULL, BLE_HS_FOREVER, &p, gap_event, NULL) != 0) {
        ESP_LOGE(TAG, "advertising failed");
    }
}

static void on_sync(void)
{
    if (ble_hs_id_infer_auto(0, &s_own_addr_type) != 0) {
        ESP_LOGE(TAG, "no BLE address");
        return;
    }
    advertise();
    ESP_LOGI(TAG, "advertising as %s", LINK_BLE_NAME);
}

static void host_task(void *arg)
{
    (void)arg;
    nimble_port_run();
    nimble_port_freertos_deinit();
}

bool link_ble_start(const link_ble_cfg_t *cfg)
{
    if (cfg == NULL || cfg->cmd_out == NULL) return false;
    s_cfg = *cfg;
    if (nimble_port_init() != ESP_OK) return false;
    ble_hs_cfg.sync_cb = on_sync;
    ble_svc_gap_init();
    ble_svc_gatt_init();
    if (ble_gatts_count_cfg(SERVICES) != 0 || ble_gatts_add_svcs(SERVICES) != 0) return false;
    if (ble_svc_gap_device_name_set(LINK_BLE_NAME) != 0) return false;
    nimble_port_freertos_init(host_task);
    return true;
}

link_ble_send_t link_ble_send(tb_char_t ch, const uint8_t *msg, size_t len)
{
    if (ch >= TB_CHAR_COUNT) return LINK_BLE_NO_PEER;
    taskENTER_CRITICAL(&s_mux);
    const uint16_t conn = s_conn, mtu = s_mtu;
    const bool sub = s_sub[ch];
    taskEXIT_CRITICAL(&s_mux);
    if (conn == BLE_HS_CONN_HANDLE_NONE || !sub) return LINK_BLE_NO_PEER;
    if (len + 3u > mtu) return LINK_BLE_TOO_LONG;
    struct os_mbuf *om = ble_hs_mbuf_from_flat(msg, (uint16_t)len);
    if (om == NULL) return LINK_BLE_BUSY;
    /* consumes om on success and on failure */
    return ble_gatts_notify_custom(conn, s_handle[ch], om) == 0 ? LINK_BLE_SENT : LINK_BLE_BUSY;
}

bool link_ble_connected(void)
{
    taskENTER_CRITICAL(&s_mux);
    const bool up = s_conn != BLE_HS_CONN_HANDLE_NONE;
    taskEXIT_CRITICAL(&s_mux);
    return up;
}

bool link_ble_subscribed(tb_char_t ch)
{
    if (ch >= TB_CHAR_COUNT) return false;
    taskENTER_CRITICAL(&s_mux);
    const bool sub = s_sub[ch];
    taskEXIT_CRITICAL(&s_mux);
    return sub;
}

uint16_t link_ble_mtu(void)
{
    taskENTER_CRITICAL(&s_mux);
    const uint16_t m = s_mtu;
    taskEXIT_CRITICAL(&s_mux);
    return m;
}

uint32_t link_ble_free_buffers(void)
{
    const int n = os_msys_num_free();
    const uint32_t f = n > 0 ? (uint32_t)n : 0u;
    taskENTER_CRITICAL(&s_mux);
    if (f < s_min_free) s_min_free = f;
    taskEXIT_CRITICAL(&s_mux);
    return f;
}

uint32_t link_ble_min_free_buffers(void)
{
    taskENTER_CRITICAL(&s_mux);
    const uint32_t m = s_min_free;
    taskEXIT_CRITICAL(&s_mux);
    return m;
}
