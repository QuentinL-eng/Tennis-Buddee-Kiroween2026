# Firmware: design

## Layout
```
firmware/
  platformio.ini              # envs: racket (espidf), native (host tests)
  partitions.csv
  sdkconfig.defaults
  main/main.c                 # wiring only (< 100 lines)
  components/
    events/                   # typed event structs + queue helpers
    ringbuf/                  # lock-free SPSC ring (host-testable)
    drivers_lsm6dsv320x/      drivers_inmp441/   drivers_battery/
    sampling/  pipeline/  audio/  link/  backlog/  fwconfig/  ota/  diag/
    storage/                  # storage interface + esp (flash) impl + fake (host)
  docs/tasks.md               # priority/core/stack/worst-case per task
  test/                       # native tests, golden files, bench/bleak_client.py
```
Each component: `include/<name>.h` is the whole public interface.

## Tasks (C3 is single-core RISC-V, so "core" = 0)
| Task | Prio | Stack | Job | Budget (to be measured) |
|---|---|---|---|---|
| sampling | 24 (highest app) | 3 KB | drain FIFO at 1 kHz into ring | < 300 µs per cycle |
| pipeline | 12 | 8 KB | core/ filters, impacts, summaries | shot compute < 20 ms (reported) |
| audio | 10 | 4 KB | I2S DMA read, trigger, model | per frame < 5 ms |
| link | 8 | 6 KB | BLE host, notify, acks, resend | queue depth reported |
| backlog | 5 | 4 KB | flash spill when idle | page write < 5 ms |
| diag | 3 | 4 KB | serial console | n/a |
Numbers are targets, replaced by measurements recorded in `docs/tasks.md`.

## Event flow
```
IMU --FIFO--> sampling --ring--> pipeline --Event(Impact/Tap/Pose)--> link --BLE--> app
                                    |  ^                                ^   |
                                    |  +-- fwconfig (cal, profile) -----+   | acks
                                    +--Event(Window)--> backlog <--------+--+
mic --I2S--> audio --Event(MicTrigger)--> pipeline
```
Events (`events.h`): `ev_impact_t`, `ev_window_t`, `ev_tap_t`, `ev_pose_t`, `ev_mic_trigger_t`, `ev_link_state_t`, `ev_cmd_t`. Each queue has one owner consumer.

## Shot slot life cycle
```
FREE -> LIVE(RAM) -> SENT -> ACKED -> FREE
          |  link absent/slow
          v
       SPILLED(flash) -> SENT -> ACKED -> ERASABLE
```
Only `backlog` moves slots to flash. Erase happens in `ERASABLE` blocks when `pipeline` reports idle.

## Backlog record (as built, `components/backlog`)
One record per 8 KB slot (2 sectors), little-endian 32-byte header, payload from byte 32:
```
| magic u16 0xB1C7 | ver u8 | flags u8 | seq u32 | shot_id u32 | len u32 | crc32 u32 | reserved 12 B | payload <= 8160 B |
```
Format version 2 (version 1 had the CRC over the payload only and ACKED = 0xF8; a version 1 record is counted as
corrupt and erased). Flags only ever lose bits: 0xFF erased -> 0xFE WRITING -> 0xFC COMPLETE -> 0xF0 ACKED. ACKED is
two bits from COMPLETE, so one flipped bit cannot acknowledge a record. The CRC covers header bytes 4-15 (seq,
shot_id, len) and then the payload. Write order: header (WRITING), payload one page per service call, CRC, COMPLETE.
Boot scan, in this order, for a slot whose first 20 bytes are not all 0xFF (FW-22: recovered or counted, nothing
else):
1. flags 0xFF or 0xFE: torn (counted).
2. bad magic or version: corrupt (counted in `crc_errors`).
3. flags ACKED: erasable, not counted.
4. any other flags value (COMPLETE, a flipped bit, an ack cut short): the CRC decides. Good = pending; bad CRC or
   bad length = corrupt (counted).
An acked record that step 4 offers again is de-duplicated by the app. `link_sm` checks every record before sending
it: the payload must be a whole packed shot whose ShotSummary has the record's shot id, otherwise the record is
dropped through `backlog_reject` (counted in `crc_errors`) and the next one is sent (FW-16). Erase only when idle,
last sector first, so a blank header means a blank slot. `seq` orders records across RAM and flash and continues after the highest complete record. Payload is
opaque to the backlog (the link stores the encoded summary + packed window). CRC-32 is `rk_crc32` from core.

## Partition table (proposed, 4 MB flash)
| Name | Type | Size | Why |
|---|---|---|---|
| nvs | data | 24 KB | config + crash log |
| otadata | data | 8 KB | boot slot |
| phy_init | data | 4 KB | RF |
| ota_0 | app | 1.25 MB | image with BLE + core |
| ota_1 | app | 1.25 MB | OTA target |
| backlog | data | 1 MB | 128 records x 8 KB (>= 117) |
| coredump | data | 64 KB | crash info |
Sum about 3.64 MB. Needs Q-FW4 confirmed.

## Storage interface
```c
typedef struct {
  int (*read)(uint32_t off, void *buf, size_t n);
  int (*write_page)(uint32_t off, const void *buf, size_t n); // bits only 1->0
  int (*erase_sector)(uint32_t off);
  uint32_t sector_size, page_size, size;
} storage_if_t;
```
Fake flash asserts a write never sets a 0 bit back to 1 without erase.

## Crash log
`fwconfig` stores last reset reason at boot (from `esp_reset_reason`), and a panic handler hook writes a small record to RTC memory; at next boot it is copied to NVS. `read_crash_log` returns it.

## Sequence: reboot with no phone
```
hit -> window RAM -> no link -> backlog.spill (idle) -> reboot
boot -> backlog.scan(CRC) -> link up -> send oldest -> ack -> mark -> erase when idle
```

## Fast-spin reboot investigation (FW-28)
Hypotheses to test, in order: brown-out from battery sag, stack overflow in pipeline, FIFO overrun -> watchdog, I2C bus hang. Crash log + reset reason identify which; fix goes in an ADR.

## Host test targets
`pio test -e native` builds events, ringbuf, pipeline, backlog, fwconfig, link-logic (the packet/ack state machine, separate from the BLE calls), with fake storage and fixture replay.

## Correctness properties
Tested with Hypothesis against a test-only cffi build of the host modules (`firmware/host/pbt/`). The test build
changes no firmware source; the three bugs the properties found were then fixed in the firmware (tasks 25-27). Hardware-only requirements (FW-1, FW-6, FW-9 on the racket, FW-26 to FW-28, FW-31) are bench tests.

### Property 1: sample indices never go backwards
*For any* sequence of FIFO reads (whole samples, partial samples, overruns, empty reads), the indices pushed to the
ring buffer strictly increase.
**Validates: Requirements FW-8**
Test: `firmware/host/pbt/test_sampling_props.py::test_indices_increase`

### Property 2: gap count equals missing samples
*For any* such sequence, `gap_samples` equals the number of indices skipped between pushed samples, and pushed +
gaps = last index + 1.
**Validates: Requirements FW-8, FW-9**
Test: `firmware/host/pbt/test_sampling_props.py::test_gaps_equal_missing`, `::test_indices_match_true_slots`,
and after a FIFO overrun `::test_indices_match_true_slots_after_overrun` (docs/kiro/pbt-findings.md #1, fixed:
`lsm_fifo_read` returns the FIFO level, `sampling_feed` places the batch `(level + 2) / 3` slots before the clock, and
the first word's slot counter corrects a clock that is one slot off).

An IMU re-initialisation mid-stream (FW-5) is the same kind of hole with no overrun flag: `sampling_restart`, then the
next words are placed by FIFO level and clock. Test: `::test_indices_match_true_slots_after_imu_restart`
(docs/kiro/pbt-findings.md #4, fixed). The clock itself (`sampling_clock_t` in `sampling.c`: anchor at every
non-empty read, counting the words a read left in the FIFO) is host-tested in `test_sampling`.

### Property 3: the ring buffer is a FIFO that never invents or loses an accepted item
*For any* interleaving of push and pop, popped items are exactly the accepted pushes, in order; a push to a full ring
is refused and counted.
**Validates: Requirements FW-8**
Test: `firmware/host/pbt/test_sampling_props.py::test_ring_fifo`

### Property 4: exactly once across disconnects and reboots
*For any* sequence of hits, connects, disconnects, partial deliveries, acks and reboots (power loss: RAM lost, flash
kept), every shot id created is either acknowledged or still pending, none is acknowledged twice, and every copy sent
of a shot is byte-identical.
**Validates: Requirements FW-15, FW-16, FW-21, FW-25**
Test: `firmware/host/pbt/test_exactly_once.py::test_exactly_once` (the `ExactlyOnce` state machine). Allowed losses,
by design: records only in RAM at a sudden power cut, and RAM records at a planned reboot when flash has no free slot.

### Property 5: a corrupt record is skipped, never delivered
*For any* bit flip in a stored backlog record, the scan after reboot skips that record and counts it; no corrupted
record is sent.
**Validates: Requirements FW-22**
Test: `firmware/host/pbt/test_exactly_once.py::test_corrupt_record_skipped` (docs/kiro/pbt-findings.md #2 and #3,
fixed: see "Backlog record").

### Property 6: flash bits only clear between erases
*For any* sequence of writes to the storage fake, a write can only change bits from 1 to 0; only erase sets them.
**Validates: Requirements FW-24**
Test: `firmware/host/pbt/test_exactly_once.py::test_storage_bits_only_clear`
