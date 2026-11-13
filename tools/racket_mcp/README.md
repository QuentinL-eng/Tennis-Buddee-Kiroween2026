# racket-mcp

An MCP server that lets Kiro test the firmware on the real racket. Spec: `.kiro/specs/kiro-workflow` (KW-12 to
KW-14).

| Tool | Uses | Needs |
|---|---|---|
| `racket_status` | USB console `status` | racket on USB |
| `read_crash_log` | USB console `reset-reason` | racket on USB |
| `capture_hits(seconds)` | `firmware/bench/cli.py --json` | Bluetooth, someone swinging |
| `run_exactly_once(swing_seconds)` | `firmware/bench/exactly_once.py` | Bluetooth, someone swinging |

Each tool returns `{ok, problem, output, ...}`. `output` is the racket's own text; parsed fields are copied from
it. A failure names the missing part: no USB port, Bluetooth permission, racket not advertising.

## Why it runs outside the agent sandbox
macOS grants Bluetooth per app. The agent's sandbox has no Bluetooth permission (CoreBluetooth scans hang there), so
the BLE tools must run in a process that does: your own Terminal. USB serial works anywhere.

## Start it (you)
```
cd ~/Projects/Hardware/Tennis-Buddee/tools/racket_mcp
uv run --frozen racket-mcp --http 127.0.0.1:8765
```
Leave that Terminal open. The first BLE call makes macOS ask whether Terminal may use Bluetooth: allow it once.
The server binds to 127.0.0.1 only.

`.kiro/settings/mcp.json` registers it as `racket` at `http://127.0.0.1:8765/mcp`. `racket-usb` is the same server
over stdio, with the BLE tools off, for use when the HTTP server is not running (disabled by default; enable it in
the MCP panel).

## Test
```
uv run --frozen --directory tools/racket_mcp pytest -q
```
A fake serial port and a fake subprocess runner, driven through a real in-process MCP client.
