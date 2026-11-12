# 0008. Partition table (4 MB flash)

Status: accepted (2026-11-11). Checked by `make partitions-check`; layout verified in the built `partitions.bin`.

## Context
FW-29 fixes the layout in Phase 1 although OTA ships in Phase 4: two equal app slots, otadata, NVS, coredump and a
backlog of at least 117 windows (FW-21). The XIAO ESP32-C3 has 4 MB flash (confirmed by the user).

## Decision (`firmware/partitions.csv`)
| Partition | Offset | Size | Reason |
|---|---|---|---|
| nvs | 0x9000 | 24 KB | shot config (~60 B), boot counter, crash log; NVS needs >= 3 pages for wear and GC |
| otadata | 0xF000 | 8 KB | OTA boot selection (fixed ESP-IDF size) |
| phy_init | 0x11000 | 4 KB | RF calibration data |
| ota_0, ota_1 | 0x20000, 0x180000 | 1408 KB each | today's image is 148 KB; NimBLE + all modules estimated < 700 KB, so 2x headroom |
| coredump | 0x2E0000 | 64 KB | ESP-IDF core dump of a crash (FW-27) |
| backlog | 0x2F0000 | 1088 KB | 136 slots of 8 KB (>= 117), custom data subtype 0x40 |

App partitions are 64 KB aligned; nothing overlaps; the table ends exactly at 4 MB.

## Consequences
The app image must stay under 1408 KB; ESP-IDF fails the build otherwise. Changing the table after units ship
means a full reflash (OTA cannot move partitions), so it should not change after Phase 1.
