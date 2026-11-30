"""make protocol / make protocol-check behaviour (requirement P-5) and the real schema (P-6, P-7, P-9, P-11)."""

import re
import shutil

from tb_protogen import __main__ as cli
from tb_protogen.load import load_file
from tb_protogen.model import build


def test_real_schema_is_valid_and_fits_the_mtu():
    raw, sha = load_file(cli.SCHEMA)
    s = build(raw, sha)
    assert all(m.max_size <= s.mtu_payload for m in s.messages)
    names = {m.name for m in s.messages}
    # P-6/P-7/P-9/P-11: the messages the spec requires exist.
    assert {"ShotSummary", "WindowChunk", "RawBlock", "Status", "AckShot", "RequestChunks", "SetTime",
            "SetShotConfig", "SetMode", "ReadCrashLog", "Reboot", "CrashLog", "Pose"} <= names
    # Exactly two modes (P-6) and four characteristics, no reserved spare.
    assert [k for k, _ in s.enum("Mode").values] == ["production", "raw_debug"]
    assert set(s.characteristics) == {"shots", "control", "status", "pose"}


def test_a_window_is_exactly_56_chunks():
    raw, sha = load_file(cli.SCHEMA)
    chunk = next(m for m in build(raw, sha).messages if m.name == "WindowChunk")
    per_chunk = next(f for f in chunk.fields if f.name == "samples").max_count
    assert 448 % per_chunk == 0 and 448 // per_chunk == 56


def test_check_passes_after_generate(tmp_path):
    files = cli.render(cli.SCHEMA)
    cli.write(files, tmp_path)
    assert cli.check(files, tmp_path) == []


def test_check_fails_when_schema_changes_without_regenerating(tmp_path):
    out = tmp_path / "generated"
    cli.write(cli.render(cli.SCHEMA), out)
    schema = tmp_path / "racket.proto.yaml"
    shutil.copy(cli.SCHEMA, schema)
    schema.write_text(re.sub(r"minor: \d+", "minor: 99", schema.read_text(), count=1))
    problems = cli.check(cli.render(schema), out)
    assert problems and all(p.startswith("stale:") for p in problems)


def test_check_reports_hand_edits_and_extra_files(tmp_path):
    files = cli.render(cli.SCHEMA)
    cli.write(files, tmp_path)
    (tmp_path / "c/src/tb_proto.c").write_text("/* hand edit */\n")
    (tmp_path / "c/include/tb_proto/handwritten.h").write_text("struct packet;\n")
    problems = cli.check(files, tmp_path)
    assert "stale: protocol/generated/c/src/tb_proto.c" in problems
    assert "extra: protocol/generated/c/include/tb_proto/handwritten.h" in problems


def test_committed_bindings_are_current():
    assert cli.check(cli.render(cli.SCHEMA), cli.OUT) == []
