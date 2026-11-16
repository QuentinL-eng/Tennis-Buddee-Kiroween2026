#include "backlog.h"

#include <string.h>

#include "rk/crc32.h"

#define MAGIC 0xB1C7u
#define FLAG_ERASED 0xFFu
#define FLAG_WRITING 0xFEu  /* bit 0 cleared */
#define FLAG_COMPLETE 0xFCu /* bits 0-1 cleared */
#define FLAG_ACKED 0xF0u    /* bits 0-3 cleared: two bits from COMPLETE, so one flipped bit never "acks" a record */
#define OFF_FLAGS 3u
#define OFF_COVERED 4u      /* the CRC covers header bytes 4..15 (seq, shot id, len), then the payload */
#define COVERED_BYTES 12u
#define OFF_CRC 16u
#define SECTORS_PER_SLOT (RK_BACKLOG_SLOT_BYTES / RK_FLASH_SECTOR_BYTES)

static void put_u32(uint8_t *p, uint32_t v)
{
    p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24);
}

static uint32_t get_u32(const uint8_t *p)
{
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static uint32_t base(uint32_t slot) { return slot * RK_BACKLOG_SLOT_BYTES; }

/* CRC of a stored record: header bytes 4..15 as read (`covered`), then the flash payload in page-sized pieces
 * (no 8 KB buffer on the stack). */
static int flash_crc(const backlog_t *b, uint32_t slot, const uint8_t *covered, uint32_t len, uint32_t *out)
{
    uint8_t buf[RK_FLASH_PAGE_BYTES];
    uint32_t crc = rk_crc32_update(0, covered, COVERED_BYTES);
    for (uint32_t done = 0; done < len;) {
        uint32_t n = len - done < sizeof buf ? len - done : (uint32_t)sizeof buf;
        if (storage_read(b->flash, base(slot) + BACKLOG_HEADER_BYTES + done, buf, n) != STORAGE_OK) return -1;
        crc = rk_crc32_update(crc, buf, n);
        done += n;
    }
    *out = crc;
    return 0;
}

static void scan_slot(backlog_t *b, uint32_t i, uint32_t *max_seq, bool *any)
{
    uint8_t h[20];
    backlog_flash_slot_t *s = &b->slots[i];
    s->erased_sectors = 0;
    s->state = SLOT_ERASABLE;
    if (storage_read(b->flash, base(i), h, sizeof h) != STORAGE_OK) return;
    bool blank = true;
    for (size_t k = 0; k < sizeof h; k++) blank = blank && h[k] == 0xFF;
    if (blank) { /* the header sector is erased last, so a blank header means a fully erased slot */
        s->state = SLOT_FREE;
        return;
    }
    /* FW-22: from here on the slot is not blank, so whatever it holds is either delivered or counted. */
    if (h[OFF_FLAGS] == FLAG_WRITING || h[OFF_FLAGS] == FLAG_ERASED) {
        b->torn++; /* power was lost before the record was complete; its seq may be half-written, ignore it */
        return;
    }
    if ((uint32_t)(h[0] | (h[1] << 8)) != MAGIC || h[2] != BACKLOG_FORMAT_VERSION) {
        b->crc_errors++; /* a damaged header, or a record of another format version: skipped, never silently */
        return;
    }
    s->e = (backlog_entry_t){ get_u32(h + 4), get_u32(h + 8), get_u32(h + 12), true };
    if (h[OFF_FLAGS] != FLAG_ACKED) {
        /* COMPLETE, or a flags byte that is none of the four values (a flipped bit, or an ack cut short): the CRC
         * decides. It covers seq, shot id and len as well as the payload, so a record that passes is delivered
         * with the id it was stored with (pbt-findings.md #2, #3). An acked record offered again is harmless:
         * the app de-duplicates by shot id. */
        uint32_t crc;
        if (s->e.len > BACKLOG_MAX_PAYLOAD || flash_crc(b, i, h + OFF_COVERED, s->e.len, &crc) != 0 ||
            crc != get_u32(h + OFF_CRC)) {
            b->crc_errors++;
            return;
        }
        s->state = SLOT_PENDING;
    }
    if (!*any || (int32_t)(s->e.seq - *max_seq) > 0) *max_seq = s->e.seq; /* checked or acked: seq is valid */
    *any = true;
}

int backlog_init(backlog_t *b, const storage_t *flash)
{
    if (b == NULL) return BACKLOG_ERR_ARG;
    memset(b, 0, sizeof *b);
    b->flash = flash;
    uint32_t max_seq = 0;
    bool any = false;
    if (flash != NULL) {
        if (flash->sector_size != RK_FLASH_SECTOR_BYTES || flash->page_size != RK_FLASH_PAGE_BYTES) {
            return BACKLOG_ERR_ARG;
        }
        b->nslots = flash->size / RK_BACKLOG_SLOT_BYTES;
        if (b->nslots > BACKLOG_MAX_FLASH_SLOTS) b->nslots = BACKLOG_MAX_FLASH_SLOTS;
        for (uint32_t i = 0; i < b->nslots; i++) scan_slot(b, i, &max_seq, &any);
    }
    b->next_seq = any ? max_seq + 1u : 1u;
    return BACKLOG_OK;
}

static uint32_t ram_count(const backlog_t *b)
{
    uint32_t n = 0;
    for (uint32_t i = 0; i < RK_BACKLOG_RAM_SLOTS; i++) n += b->ram[i].used;
    return n;
}

int backlog_put(backlog_t *b, uint32_t shot_id, const void *payload, uint32_t len)
{
    if (b == NULL || payload == NULL || len > BACKLOG_MAX_PAYLOAD) return BACKLOG_ERR_ARG;
    for (uint32_t i = 0; i < RK_BACKLOG_RAM_SLOTS; i++) {
        if (!b->ram[i].used) {
            b->ram[i].used = true;
            b->ram[i].e = (backlog_entry_t){ b->next_seq++, shot_id, len, false };
            memcpy(b->ram[i].payload, payload, len);
            return BACKLOG_OK;
        }
    }
    b->dropped++;
    return BACKLOG_ERR_FULL;
}

bool backlog_oldest(backlog_t *b, backlog_entry_t *out)
{
    bool found = false;
    for (uint32_t i = 0; i < RK_BACKLOG_RAM_SLOTS; i++) {
        if (b->ram[i].used && (!found || (int32_t)(b->ram[i].e.seq - out->seq) < 0)) {
            *out = b->ram[i].e;
            found = true;
        }
    }
    for (uint32_t i = 0; i < b->nslots; i++) {
        if (b->slots[i].state == SLOT_PENDING && (!found || (int32_t)(b->slots[i].e.seq - out->seq) < 0)) {
            *out = b->slots[i].e;
            found = true;
        }
    }
    return found;
}

int backlog_read(backlog_t *b, uint32_t seq, void *buf, uint32_t cap)
{
    for (uint32_t i = 0; i < RK_BACKLOG_RAM_SLOTS; i++) {
        if (b->ram[i].used && b->ram[i].e.seq == seq) {
            if (cap < b->ram[i].e.len) return BACKLOG_ERR_ARG;
            memcpy(buf, b->ram[i].payload, b->ram[i].e.len);
            return (int)b->ram[i].e.len;
        }
    }
    for (uint32_t i = 0; i < b->nslots; i++) {
        if (b->slots[i].state == SLOT_PENDING && b->slots[i].e.seq == seq) {
            if (cap < b->slots[i].e.len) return BACKLOG_ERR_ARG;
            if (storage_read(b->flash, base(i) + BACKLOG_HEADER_BYTES, buf, b->slots[i].e.len) != STORAGE_OK) {
                return BACKLOG_ERR_STORAGE;
            }
            return (int)b->slots[i].e.len;
        }
    }
    return BACKLOG_ERR_UNKNOWN;
}

static void abort_spill(backlog_t *b)
{
    b->slots[b->spill_slot].state = SLOT_ERASABLE;
    b->slots[b->spill_slot].erased_sectors = 0;
    b->spilling = false;
}

int backlog_ack(backlog_t *b, uint32_t seq)
{
    for (uint32_t i = 0; i < RK_BACKLOG_RAM_SLOTS; i++) {
        if (b->ram[i].used && b->ram[i].e.seq == seq) {
            if (b->spilling && b->spill_ram == i) abort_spill(b);
            b->ram[i].used = false;
            return BACKLOG_OK;
        }
    }
    for (uint32_t i = 0; i < b->nslots; i++) {
        if (b->slots[i].state == SLOT_PENDING && b->slots[i].e.seq == seq) {
            const uint8_t acked = FLAG_ACKED;
            b->slots[i].state = SLOT_ERASABLE; /* even if the flag write fails: a resend is deduplicated by the app */
            b->slots[i].erased_sectors = 0;
            return storage_write(b->flash, base(i) + OFF_FLAGS, &acked, 1) == STORAGE_OK ? BACKLOG_OK
                                                                                           : BACKLOG_ERR_STORAGE;
        }
    }
    return BACKLOG_ERR_UNKNOWN;
}

int backlog_reject(backlog_t *b, uint32_t seq)
{
    int rc = backlog_ack(b, seq);
    if (rc != BACKLOG_ERR_UNKNOWN) b->crc_errors++;
    return rc;
}

static int spill_start(backlog_t *b)
{
    uint32_t oldest = RK_BACKLOG_RAM_SLOTS;
    for (uint32_t i = 0; i < RK_BACKLOG_RAM_SLOTS; i++) {
        if (b->ram[i].used && (oldest == RK_BACKLOG_RAM_SLOTS || (int32_t)(b->ram[i].e.seq - b->ram[oldest].e.seq) < 0)) {
            oldest = i;
        }
    }
    uint32_t slot = b->nslots;
    for (uint32_t i = 0; i < b->nslots && slot == b->nslots; i++) {
        if (b->slots[i].state == SLOT_FREE) slot = i;
    }
    if (oldest == RK_BACKLOG_RAM_SLOTS || slot == b->nslots) return 0; /* nothing to do now */
    const backlog_entry_t *e = &b->ram[oldest].e;
    uint8_t h[16];
    h[0] = (uint8_t)MAGIC; h[1] = (uint8_t)(MAGIC >> 8); h[2] = BACKLOG_FORMAT_VERSION; h[3] = FLAG_WRITING;
    put_u32(h + 4, e->seq);
    put_u32(h + 8, e->shot_id);
    put_u32(h + 12, e->len);
    b->spilling = true;
    b->spill_ram = oldest;
    b->spill_slot = slot;
    b->spill_done = 0;
    b->spill_phase = 0;
    b->slots[slot].state = SLOT_WRITING;
    b->slots[slot].e = *e;
    b->slots[slot].e.in_flash = true;
    if (storage_write(b->flash, base(slot), h, sizeof h) != STORAGE_OK) {
        abort_spill(b);
        return BACKLOG_ERR_STORAGE;
    }
    return 1;
}

static int spill_step(backlog_t *b)
{
    backlog_ram_slot_t *r = &b->ram[b->spill_ram];
    const uint32_t at = base(b->spill_slot);
    int rc = STORAGE_OK;
    if (b->spill_phase == 0) {
        uint32_t off = BACKLOG_HEADER_BYTES + b->spill_done;
        uint32_t room = RK_FLASH_PAGE_BYTES - off % RK_FLASH_PAGE_BYTES; /* never cross a page */
        uint32_t n = r->e.len - b->spill_done < room ? r->e.len - b->spill_done : room;
        if (n > 0) rc = storage_write(b->flash, at + off, r->payload + b->spill_done, n);
        b->spill_done += n;
        if (b->spill_done == r->e.len) b->spill_phase = 1;
    } else if (b->spill_phase == 1) {
        uint8_t crc[4], covered[COVERED_BYTES];
        put_u32(covered, r->e.seq);
        put_u32(covered + 4, r->e.shot_id);
        put_u32(covered + 8, r->e.len);
        put_u32(crc, rk_crc32_update(rk_crc32_update(0, covered, sizeof covered), r->payload, r->e.len));
        rc = storage_write(b->flash, at + OFF_CRC, crc, sizeof crc);
        b->spill_phase = 2;
    } else {
        const uint8_t complete = FLAG_COMPLETE;
        rc = storage_write(b->flash, at + OFF_FLAGS, &complete, 1);
        if (rc == STORAGE_OK) {
            b->slots[b->spill_slot].state = SLOT_PENDING; /* now safe in flash: free the RAM copy */
            r->used = false;
            b->spilling = false;
        }
    }
    if (rc != STORAGE_OK) {
        abort_spill(b); /* the RAM copy is still there and still pending */
        return BACKLOG_ERR_STORAGE;
    }
    return BACKLOG_OK;
}

static int erase_step(backlog_t *b)
{
    for (uint32_t i = 0; i < b->nslots; i++) {
        backlog_flash_slot_t *s = &b->slots[i];
        if (s->state != SLOT_ERASABLE) continue;
        /* last sector first, the header sector last: a blank header then always means a blank slot */
        uint32_t sector = SECTORS_PER_SLOT - 1u - s->erased_sectors;
        if (storage_erase_sector(b->flash, base(i) + sector * RK_FLASH_SECTOR_BYTES) != STORAGE_OK) {
            return BACKLOG_ERR_STORAGE;
        }
        if (++s->erased_sectors == SECTORS_PER_SLOT) {
            s->state = SLOT_FREE;
            s->erased_sectors = 0;
        }
        return BACKLOG_OK;
    }
    return BACKLOG_OK;
}

int backlog_service(backlog_t *b, bool idle, bool link_up)
{
    if (b->flash == NULL) return BACKLOG_OK;
    if (b->spilling) return spill_step(b);
    if (ram_count(b) > (link_up ? RK_BACKLOG_SPILL_ABOVE : 0u)) {
        int rc = spill_start(b);
        if (rc != 0) return rc < 0 ? rc : BACKLOG_OK;
    }
    return idle ? erase_step(b) : BACKLOG_OK;
}

backlog_stats_t backlog_stats(const backlog_t *b)
{
    backlog_stats_t s = { 0 };
    s.ram = ram_count(b);
    s.flash_slots = b->nslots;
    for (uint32_t i = 0; i < b->nslots; i++) {
        s.flash += b->slots[i].state == SLOT_PENDING;
        s.flash_free += b->slots[i].state == SLOT_FREE;
    }
    s.dropped = b->dropped;
    s.crc_errors = b->crc_errors;
    s.torn = b->torn;
    return s;
}
