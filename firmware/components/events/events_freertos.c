/* Device implementation of events.h on FreeRTOS static queues. */
#include "events.h"

static TickType_t ticks(uint32_t ms)
{
    return ms == EVQ_FOREVER ? portMAX_DELAY : pdMS_TO_TICKS(ms);
}

static void note_depth(evq_t *q)
{
    UBaseType_t n = uxQueueMessagesWaiting(q->q);
    if (n > q->high_water) q->high_water = (uint32_t)n;
}

bool evq_init(evq_t *q, void *storage, size_t item_size, uint32_t depth)
{
    if (q == NULL || storage == NULL || item_size == 0 || depth == 0) return false;
    q->item_size = item_size;
    q->depth = depth;
    q->high_water = 0;
    q->q = xQueueCreateStatic(depth, item_size, storage, &q->q_state);
    return q->q != NULL;
}

bool evq_send(evq_t *q, const void *item, uint32_t timeout_ms)
{
    if (xQueueSend(q->q, item, ticks(timeout_ms)) != pdTRUE) return false;
    note_depth(q);
    return true;
}

bool evq_receive(evq_t *q, void *out, uint32_t timeout_ms)
{
    return xQueueReceive(q->q, out, ticks(timeout_ms)) == pdTRUE;
}

uint32_t evq_count(evq_t *q)
{
    return (uint32_t)uxQueueMessagesWaiting(q->q);
}

uint32_t evq_high_water(evq_t *q)
{
    return q->high_water;
}
