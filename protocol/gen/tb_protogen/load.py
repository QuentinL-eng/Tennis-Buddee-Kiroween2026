"""Load the protocol YAML, refusing duplicate keys (PyYAML silently keeps the last one)."""

from __future__ import annotations

import hashlib
from pathlib import Path

import yaml


class DuplicateKeyError(ValueError):
    pass


class _StrictLoader(yaml.SafeLoader):
    pass


def _construct_mapping(loader: _StrictLoader, node: yaml.MappingNode, deep: bool = False) -> dict:
    seen: dict = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=deep)
        if key in seen:
            line = key_node.start_mark.line + 1
            raise DuplicateKeyError(f"duplicate key {key!r} at line {line}")
        seen[key] = loader.construct_object(value_node, deep=deep)
    return seen


_StrictLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _construct_mapping)


def load_text(text: str) -> dict:
    return yaml.load(text, Loader=_StrictLoader)  # noqa: S506 (SafeLoader subclass)


def load_file(path: Path) -> tuple[dict, str]:
    """Return (raw schema dict, SHA-256 of the file bytes)."""
    data = path.read_bytes()
    return load_text(data.decode("utf-8")), hashlib.sha256(data).hexdigest()
