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
Flags only ever lose bits: 0xFF erased -> 0xFE WRITING -> 0xFC COMPLETE -> 0xF8 ACKED. Write order: header (WRITING),
payload one page per service call, CRC, COMPLETE. Boot scan: COMPLETE + CRC ok = pending; WRITING = torn (counted);
ACKED, bad CRC (counted) or garbage = erasable. Erase only when idle, last sector first, so a blank header means a
blank slot. `seq` orders records across RAM and flash and continues after the highest complete record. Payload is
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
