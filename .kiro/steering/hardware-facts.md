---
inclusion: manual
---

# Hardware facts (manual: type `#hardware-facts` or `/hardware-facts`)

Facts are not copied here. Each lives in one file, loaded below, so this page can never go stale.

Board: Seeed XIAO ESP32-C3, 4 MB flash; LSM6DSV320X IMU on I2C; INMP441 mic on I2S. Pins, bus address, sample rate,
sensor ranges and every assumed constant, with unit and provenance:
#[[file:core/include/rk/config.h]]

Firmware build target, board and flash size:
#[[file:firmware/platformio.ini]]

Flash layout:
#[[file:firmware/partitions.csv]]

Gyro range decision and the FS_G codes not to use:
#[[file:docs/adr/0004-gyro-full-scale.md]]

Exact 1000 Hz sampling (HAODR) and the first bench readings:
#[[file:docs/adr/0009-imu-1khz-haodr.md]]

Tool and toolchain versions:
#[[file:docs/adr/0002-tool-versions.md]]

When the hardware disagrees with a document, the old firmware backup (`runs/racket-backup/`, disassembled) is the
evidence; the build prompt's pin table was wrong once (mic pins).
