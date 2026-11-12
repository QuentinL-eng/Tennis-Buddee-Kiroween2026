"""Check firmware/partitions.csv against the firmware requirements (FW-29, FW-21, FW-32)."""

from __future__ import annotations

import sys
from dataclasses import dataclass
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
CSV = REPO / "firmware" / "partitions.csv"
FLASH = 4 * 1024 * 1024
TABLE_END = 0x9000           # bootloader + partition table occupy 0x0..0x9000
APP_ALIGN = 0x10000          # ESP-IDF: app partitions on 64 KB boundaries
SECTOR = 0x1000
BACKLOG_SLOT = 8192          # RK_BACKLOG_SLOT_BYTES
MIN_BACKLOG_SLOTS = 117      # FW-21


@dataclass
class Part:
    name: str
    type: str
    subtype: str
    offset: int
    size: int


def parse(text: str) -> list[Part]:
    parts = []
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        name, ptype, sub, off, size = (c.strip() for c in line.split(",")[:5])
        parts.append(Part(name, ptype, sub, int(off, 0), int(size, 0)))
    return parts


def check(parts: list[Part]) -> list[str]:
    errs = []
    by = {p.name: p for p in parts}
    for need in ("nvs", "otadata", "ota_0", "ota_1", "coredump", "backlog"):
        if need not in by:
            errs.append(f"missing partition {need}")
    if errs:
        return errs
    for p in parts:
        if p.offset < TABLE_END:
            errs.append(f"{p.name} overlaps the bootloader / partition table")
        if p.offset % SECTOR or p.size % SECTOR:
            errs.append(f"{p.name} is not sector-aligned")
        if p.type == "app" and p.offset % APP_ALIGN:
            errs.append(f"{p.name} app partition not 64 KB aligned")
        if p.offset + p.size > FLASH:
            errs.append(f"{p.name} ends beyond 4 MB")
    ordered = sorted(parts, key=lambda p: p.offset)
    for a, b in zip(ordered, ordered[1:]):
        if a.offset + a.size > b.offset:
            errs.append(f"{a.name} overlaps {b.name}")
    if by["ota_0"].size != by["ota_1"].size:
        errs.append("ota_0 and ota_1 differ in size (OTA could not swap)")
    if by["backlog"].size // BACKLOG_SLOT < MIN_BACKLOG_SLOTS:
        errs.append(f"backlog holds {by['backlog'].size // BACKLOG_SLOT} slots, needs {MIN_BACKLOG_SLOTS}")
    if by["backlog"].size % BACKLOG_SLOT:
        errs.append("backlog is not a whole number of 8 KB slots")
    return errs


def main() -> int:
    parts = parse(CSV.read_text())
    errs = check(parts)
    for e in errs:
        print(e, file=sys.stderr)
    if errs:
        return 1
    b = next(p for p in parts if p.name == "backlog")
    print(f"partitions ok: {len(parts)} partitions, backlog {b.size // BACKLOG_SLOT} slots, "
          f"app slot {next(p for p in parts if p.name == 'ota_0').size // 1024} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
