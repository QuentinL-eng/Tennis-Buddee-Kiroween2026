"""Capture session file formats (capture spec CAP-5, CAP-13, CAP-25): the stamped racket packet file, and the checks of
the session manifest and the label file against their schemas.

Stamped file `racket.rkstamp`: the 8 bytes b"RKSTAMP1", then records
    [u16 little-endian length n][u64 little-endian phone time in ns][n bytes: one protocol v2 message, as received]
The phone time is the monotonic clock video and audio timestamps use (CAP-16). Dropping the 8-byte stamps and the magic
gives exactly the replay format (replay/FORMAT.md), so every replay runner reads a stamped file after `strip`.
"""

from __future__ import annotations

import json
import struct
from collections.abc import Iterable, Iterator
from pathlib import Path

import jsonschema

MAGIC = b"RKSTAMP1"
SCHEMA_DIR = Path(__file__).resolve().parent / "schema"
MAX_MESSAGE = 0xFFFF


class FormatError(ValueError):
    pass


def write_stamped(path: Path, records: Iterable[tuple[int, bytes]]) -> None:
    """records: (phone time in ns, message bytes)."""
    with path.open("wb") as f:
        f.write(MAGIC)
        for t_ns, msg in records:
            if not 0 <= t_ns < 1 << 64 or not 0 < len(msg) <= MAX_MESSAGE:
                raise FormatError(f"bad record: time {t_ns}, {len(msg)} bytes")
            f.write(struct.pack("<HQ", len(msg), t_ns))
            f.write(msg)


def read_stamped(path: Path) -> Iterator[tuple[int, bytes]]:
    """Yield (phone time in ns, message bytes). A cut-off last record (the app died mid-write) ends the file quietly:
    everything before it is whole. Anything else wrong raises FormatError."""
    data = path.read_bytes()
    if data[: len(MAGIC)] != MAGIC:
        raise FormatError(f"{path.name}: not a stamped packet file (no {MAGIC!r} header)")
    at = len(MAGIC)
    while at < len(data):
        if at + 10 > len(data):
            return
        n, t_ns = struct.unpack_from("<HQ", data, at)
        if n == 0:
            raise FormatError(f"{path.name}: empty record at byte {at}")
        if at + 10 + n > len(data):
            return
        yield t_ns, data[at + 10 : at + 10 + n]
        at += 10 + n


def strip(stamped: Path, out: Path) -> int:
    """Write the replay-format file (replay/FORMAT.md) from a stamped file. Returns the number of records."""
    count = 0
    with out.open("wb") as f:
        for _t, msg in read_stamped(stamped):
            f.write(struct.pack("<H", len(msg)))
            f.write(msg)
            count += 1
    return count


def _errors(schema_name: str, obj: object) -> list[str]:
    schema = json.loads((SCHEMA_DIR / schema_name).read_text())
    v = jsonschema.Draft202012Validator(schema)
    out = []
    for e in sorted(v.iter_errors(obj), key=lambda e: [str(p) for p in e.path]):
        where = "/".join(str(p) for p in e.path) or "(root)"
        out.append(f"{where}: {e.message}")
    return out


def manifest_problems(manifest: object) -> list[str]:
    """Empty list = a valid session manifest."""
    return _errors("session.manifest.schema.json", manifest)


def labels_problems(labels: object) -> list[str]:
    """Empty list = a valid label file. A failed label that still holds a number is a problem (CAP-26)."""
    return _errors("labels.schema.json", labels)
