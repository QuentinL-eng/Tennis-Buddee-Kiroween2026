/* Shot backlog (FW-21..FW-25): records wait in RAM, spill to a flash partition when the link is slow or absent,
 * survive reboots, and are handed to the link oldest first. A record is an opaque payload (the link stores the
 * encoded ShotSummary + packed window); the backlog never interprets it.
 *
 * Flash slot (RK_BACKLOG_SLOT_BYTES), written only by clearing bits, in this order:
 *   1. header with flags = WRITING   2. payload, one page per backlog_service() call   3. CRC   4. flags = COMPLETE
 *   later: flags = ACKED (erasable). Erase happens only when idle, one sector per call, the header sector last.
 * The CRC covers seq, shot id, len and the payload. At boot every slot that is not blank is either recovered or
 * counted (FW-22): a record cut short is `torn`; a bad magic, version, length or CRC is `crc_errors`.
 * Not thread-safe: one task owns the backlog. */
#ifndef BACKLOG_H
#define BACKLOG_H

#include <stdbool.h>
#include <stdint.h>

#include "rk/config.h"
#include "storage.h"

#define BACKLOG_HEADER_BYTES 32u
#define BACKLOG_MAX_PAYLOAD (RK_BACKLOG_SLOT_BYTES - BACKLOG_HEADER_BYTES)
#define BACKLOG_MAX_FLASH_SLOTS 256u /* up to a 2 MB partition */
#define BACKLOG_FORMAT_VERSION 2u /* 2: the CRC covers header bytes 4..15; ACKED is 0xF0 (was 0xF8) */

typedef enum {
    BACKLOG_OK = 0,
    BACKLOG_ERR_ARG = -1,
    BACKLOG_ERR_FULL = -2,     /* RAM full and nothing could be spilled: the record was dropped and counted */
    BACKLOG_ERR_UNKNOWN = -3,  /* no record with that sequence number */
    BACKLOG_ERR_STORAGE = -4   /* flash refused an operation */
} backlog_status_t;

typedef struct {
    uint32_t seq;      /* order of arrival; continues across reboots */
    uint32_t shot_id;
    uint32_t len;
    bool in_flash;
} backlog_entry_t;

typedef struct {
    uint32_t ram;          /* records waiting in RAM */
    uint32_t flash;        /* records waiting in flash */
    uint32_t flash_free;   /* erased slots ready for a spill */
    uint32_t flash_slots;
    uint32_t dropped;      /* records lost because RAM and flash were full */
    uint32_t crc_errors;   /* records skipped as corrupt: bad magic, version, length or CRC at boot, or rejected */
    uint32_t torn;         /* records cut short by a power loss */
} backlog_stats_t;

typedef enum { SLOT_FREE, SLOT_WRITING, SLOT_PENDING, SLOT_ERASABLE } backlog_slot_state_t;

typedef struct {
    bool used;
    backlog_entry_t e;
    uint8_t payload[BACKLOG_MAX_PAYLOAD];
} backlog_ram_slot_t;

typedef struct {
    uint8_t state;         /* backlog_slot_state_t */
    uint8_t erased_sectors; /* erase progress of an ERASABLE slot */
    backlog_entry_t e;
} backlog_flash_slot_t;

/* State; fields are private to backlog.c but public so the owner can allocate it statically (~34 KB). */
typedef struct {
    const storage_t *flash;
    uint32_t next_seq;
    backlog_ram_slot_t ram[RK_BACKLOG_RAM_SLOTS];
    backlog_flash_slot_t slots[BACKLOG_MAX_FLASH_SLOTS];
    uint32_t nslots;
    /* spill in progress: RAM record `spill_ram` -> flash slot `spill_slot`, `spill_done` payload bytes written */
    bool spilling;
    uint8_t spill_phase; /* 0 payload, 1 CRC, 2 COMPLETE flag */
    uint32_t spill_ram, spill_slot, spill_done;
    uint32_t dropped, crc_errors, torn;
} backlog_t;

/* Scan the flash partition and recover pending records (FW-25). `flash` may be NULL (RAM only). */
int backlog_init(backlog_t *b, const storage_t *flash);

/* Add a record to RAM. Never touches flash. */
int backlog_put(backlog_t *b, uint32_t shot_id, const void *payload, uint32_t len);

/* The oldest pending record, RAM or flash. False if the backlog is empty. */
bool backlog_oldest(backlog_t *b, backlog_entry_t *out);

/* Copy a record's payload to buf (cap bytes). Returns the payload length or a negative backlog_status_t. */
int backlog_read(backlog_t *b, uint32_t seq, void *buf, uint32_t cap);

/* The app acknowledged the record: free it (RAM) or mark it erasable (flash: one small write). */
int backlog_ack(backlog_t *b, uint32_t seq);

/* The owner found the record unusable (e.g. its payload does not hold the shot id it was stored under): drop it
 * like an ack, and count it in crc_errors so the loss is visible in Status (FW-22). */
int backlog_reject(backlog_t *b, uint32_t seq);

/* One bounded step: write at most one flash page of a spill, or (only when `idle`) erase one sector.
 * While `link_up`, records spill only once more than RK_BACKLOG_SPILL_ABOVE wait in RAM (they usually go out first);
 * with no link, every record spills, so hits made with no phone survive a power-off. Call it regularly. */
int backlog_service(backlog_t *b, bool idle, bool link_up);

backlog_stats_t backlog_stats(const backlog_t *b);

#endif /* BACKLOG_H */
