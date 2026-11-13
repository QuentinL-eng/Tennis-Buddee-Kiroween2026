"""racket-mcp: test Tennis Buddee firmware on the real racket (kiro-workflow KW-12 to KW-14).

    racket-mcp                       stdio (Kiro launches it). USB tools work anywhere; BLE tools only if the
                                     launching app has Bluetooth permission.
    racket-mcp --http 127.0.0.1:8765 streamable HTTP at http://127.0.0.1:8765/mcp, started from your own Terminal,
                                     so the BLE tools inherit that Terminal's Bluetooth permission.

Every tool returns the racket's own output. Parsed fields are copied from that output, never computed or guessed;
a failure names the part that is missing (USB port, Bluetooth, the person swinging).
"""

from __future__ import annotations

import argparse
import re
import sys

from mcp.server.mcpserver import MCPServer

from . import bench
from .console import Console, ConsoleError

INSTRUCTIONS = (
    "Tools for the Tennis Buddee racket. racket_status and read_crash_log use the USB console. capture_hits and "
    "run_exactly_once use Bluetooth and need a person at the racket: tell them what to do (swing into the palm) "
    "before calling. Report the racket's output as-is; never fill in a value it did not print."
)

FIELDS = {
    "samples": r"samples (\d+)",
    "gaps": r"gaps (\d+)",
    "overruns": r"overruns (\d+)",
    "hits": r"(\d+) hits",
    "mic_check": r"mic check (-?\d+)",
    "ble": r"ble (\w+)",
    "boot": r"boot (\d+)",
    "reset_reason": r"reset reason (\d+)",
}


def fields(text: str) -> dict:
    return {k: (int(m.group(1)) if m.group(1).lstrip("-").isdigit() else m.group(1))
            for k, rx in FIELDS.items() if (m := re.search(rx, text))}


def make_server(console: Console | None = None, runner=bench.run) -> MCPServer:
    console = console or Console()
    mcp = MCPServer("racket", instructions=INSTRUCTIONS)

    def console_tool(cmd: str) -> dict:
        try:
            text = console.command(cmd)
        except ConsoleError as e:
            return {"ok": False, "problem": str(e), "output": ""}
        return {"ok": True, "problem": None, "fields": fields(text), "output": text}

    @mcp.tool()
    def racket_status() -> dict:
        """USB console `status`: sample counts, gaps, FIFO overruns, flash erases, pipeline, mic, BLE, task stacks."""
        return console_tool("status")

    @mcp.tool()
    def read_crash_log() -> dict:
        """USB console `reset-reason`: reset reason code, boot count, and the stored crash record (task, PC, uptime)."""
        r = console_tool("reset-reason")
        if r["ok"]:
            r["crash_log_empty"] = "crash log: empty" in r["output"]
        return r

    @mcp.tool()
    def capture_hits(seconds: float = 30.0) -> dict:
        """Connect over Bluetooth, set the time, and record every hit for `seconds` (1-600). Someone must swing the
        racket into their palm meanwhile. Returns each whole shot's id, time and detector, plus the client output."""
        if not 1 <= seconds <= 600:
            return {"ok": False, "problem": "seconds must be between 1 and 600", "output": ""}
        return bench.capture_hits(seconds, runner=runner)

    @mcp.tool()
    def run_exactly_once(swing_seconds: float = 20.0) -> dict:
        """Bluetooth exactly-once test: no acks while someone swings into their palm for `swing_seconds`, reboot,
        reconnect, ack all. PASS means every shot arrived whole, identical on re-send, none lost, backlog empty."""
        if not 5 <= swing_seconds <= 120:
            return {"ok": False, "problem": "swing_seconds must be between 5 and 120", "output": ""}
        return bench.run_exactly_once(swing_seconds, runner=runner)

    return mcp


def parse_http(value: str) -> tuple[str, int]:
    host, _, port = value.rpartition(":")
    if host not in ("127.0.0.1", "localhost", "::1", "[::1]"):
        raise argparse.ArgumentTypeError("racket-mcp binds to loopback only (127.0.0.1)")
    return host.strip("[]"), int(port)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--http", type=parse_http, metavar="127.0.0.1:PORT", help="serve streamable HTTP on loopback")
    args = ap.parse_args(argv)
    server = make_server()
    if args.http:
        host, port = args.http
        print(f"racket-mcp on http://{host}:{port}/mcp (Ctrl-C to stop)", file=sys.stderr)
        server.run("streamable-http", host=host, port=port)
    else:
        server.run("stdio")
    return 0


if __name__ == "__main__":
    sys.exit(main())
