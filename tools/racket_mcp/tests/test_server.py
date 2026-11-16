"""racket-mcp with a fake serial port and a fake subprocess runner, driven through a real in-process MCP client."""

import asyncio
import json
from pathlib import Path

import pytest

from racket_mcp import bench, server
from racket_mcp.console import Console, ConsoleError, find_port

STATUS = ("samples 40965  gaps 0 (partial 0, overruns 0, ring full 0)  worst read 4211 us\n"
          "pipeline 40965 samples, 0 refused, 6 hits, 0 events lost, 0 windows lost\n"
          "mic check 0  frames 7813  clipped 0  triggers 0 (lost 0, to core 0)\nble advertising, MTU 23")


class FakeSerial:
    def __init__(self, replies: dict[str, str]):
        self.replies, self.pending = replies, b""

    def read(self, n):
        out, self.pending = self.pending, b""
        return out

    def write(self, data):
        self.pending = self.replies.get(data.decode().strip(), "").encode()

    def close(self):
        pass


def console(replies) -> Console:
    return Console(port="/dev/fake", serial_factory=lambda port: FakeSerial(replies))


def call(srv, tool: str, args: dict | None = None) -> dict:
    async def go():
        from mcp import Client
        async with Client(srv) as c:
            names = {t.name for t in (await c.list_tools()).tools}
            assert names == {"racket_status", "read_crash_log", "capture_hits", "run_exactly_once"}
            r = await c.call_tool(tool, args or {})
            return r.structured_content if r.structured_content is not None else json.loads(r.content[0].text)
    out = asyncio.run(go())
    return out.get("result", out) if isinstance(out, dict) and set(out) == {"result"} else out


def test_status_returns_the_racket_text_and_copied_fields():
    srv = server.make_server(console=console({"status": STATUS}))  # fake port: never touches real hardware
    r = call(srv, "racket_status")
    assert r["ok"] and r["output"] == STATUS
    assert r["fields"] == {"samples": 40965, "gaps": 0, "overruns": 0, "hits": 6, "mic_check": 0, "ble": "advertising"}


def test_crash_log():
    srv = server.make_server(console=console({"reset-reason": "reset reason 3, boot 35\ncrash log: empty"}))
    r = call(srv, "read_crash_log")
    assert r["crash_log_empty"] is True and r["fields"] == {"boot": 35, "reset_reason": 3}


def test_missing_usb_port_is_named(tmp_path):
    with pytest.raises(ConsoleError, match="Plug the racket in"):
        find_port(str(tmp_path / "cu.usbmodem*"))


def test_silent_port_is_named():
    with pytest.raises(ConsoleError, match="did not answer"):
        console({}).command("status")


def fake_runner(exit_code, output, jsonl=None):
    def run(argv, timeout_s, cwd=bench.REPO):
        run.argv, run.timeout = argv, timeout_s
        if jsonl is not None and "--json" in argv:
            Path(argv[argv.index("--json") + 1]).write_text("".join(json.dumps(x) + "\n" for x in jsonl))
        return bench.Result(exit_code, output)
    return run


def test_capture_hits_reads_the_clients_json():
    shot = {"shot_id": (29 << 16) | 3, "time": {"unix_ms": 1}, "detector": "HIGHG_JUMP", "samples": [[0] * 9] * 512}
    r = bench.capture_hits(5, runner=fake_runner(0, "connected to TennisBuddee\nHIT 29.3 ...", [shot]))
    assert r["ok"] and r["hits"] == [{"shot_id": "29.3", "time": {"unix_ms": 1}, "detector": "HIGHG_JUMP",
                                      "window_samples": 512}]


def test_bluetooth_failures_are_named_not_timeouts():
    hung = bench.capture_hits(5, runner=fake_runner(None, "scanning for a750 ..."))
    assert not hung["ok"] and "no Bluetooth permission" in hung["problem"]
    gone = bench.capture_hits(5, runner=fake_runner(2, "racket not found"))
    assert "racket not found" in gone["problem"]


def test_exactly_once_verdict():
    out = "1/3 no acks\n...\n3/3 verdict\nPASS 7 shots, each delivered whole ..."
    r = bench.run_exactly_once(20, runner=fake_runner(0, "connected to x\n" + out))
    assert r["ok"] and r["verdict"].startswith("PASS")
    bad = bench.run_exactly_once(20, runner=fake_runner(1, "connected to x\nFAIL boot 30: shots [2] never arrived"))
    assert not bad["ok"] and bad["verdict"].startswith("FAIL")


def test_tool_limits_through_mcp():
    srv = server.make_server(console=console({}), runner=fake_runner(0, ""))
    assert call(srv, "capture_hits", {"seconds": 0})["problem"].startswith("seconds must be")
    assert call(srv, "run_exactly_once", {"swing_seconds": 999})["problem"].startswith("swing_seconds must be")


def test_http_binds_loopback_only():
    assert server.parse_http("127.0.0.1:8765") == ("127.0.0.1", 8765)
    with pytest.raises(Exception, match="loopback"):
        server.parse_http("0.0.0.0:8765")
